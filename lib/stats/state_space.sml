(* Linear Gaussian state-space models: Joseph-stabilized Kalman filter with exact
   missing-`NaN` projection and exact diffuse initialization, RTS state and
   disturbance smoothers, Durbin-Koopman simulation smoother, structural time
   series, and Hamilton-Kim Markov-switching autoregressive models.

   Implements: STATE_SPACE *)
structure StateSpace :> STATE_SPACE =
struct
  datatype 'a tv =
      TimeInvariant of 'a
    | TimeVarying of 'a vector

  type ssm_spec = {
    Z : Tensor.f64 tv,
    T : Tensor.f64 tv,
    R : Tensor.f64 tv,
    Q : Tensor.f64 tv,
    H : Tensor.f64 tv,
    d : Tensor.f64 tv option,
    c : Tensor.f64 tv option,
    a1 : Tensor.f64,
    P1 : Tensor.f64,
    diffuse : bool
  }

  type kalman_result = {
    filteredStates : Tensor.f64,
    filteredCov : Tensor.f64,
    predictedStates : Tensor.f64,
    predictedCov : Tensor.f64,
    predictedInfCov : Tensor.f64,
    innovations : Tensor.f64,
    innovationCov : Tensor.f64,
    obsMask : Tensor.mask,
    logLik : real,
    logLikTerms : Tensor.f64,
    diffuseSteps : int,
    forecastState : Tensor.f64,
    forecastCov : Tensor.f64
  }

  type smooth_result = {
    filtered : kalman_result,
    smoothedStates : Tensor.f64,
    smoothedCov : Tensor.f64,
    smoothedEta : Tensor.f64,
    smoothedEtaCov : Tensor.f64,
    smoothedEps : Tensor.f64,
    smoothedEpsCov : Tensor.f64,
    logLik : real
  }

  datatype structural_kind =
      LocalLevel
    | LocalLinearTrend
    | BstsSeasonal of int

  type structural_fit = {
    kind : structural_kind,
    spec : ssm_spec,
    filter : kalman_result,
    smooth : smooth_result,
    obsVar : real,
    levelVar : real,
    slopeVar : real option,
    seasonalVar : real option,
    level : Tensor.f64,
    slope : Tensor.f64 option,
    seasonal : Tensor.f64 option,
    residuals : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real,
    converged : bool
  }

  type markov_switching_spec = {
    kRegimes : int,
    arOrder : int,
    switchingVariance : bool,
    switchingAr : bool,
    maxIter : int,
    tol : real
  }

  type markov_switching_fit = {
    kRegimes : int,
    arOrder : int,
    regimeMeans : Tensor.f64,
    regimeAr : Tensor.f64,
    regimeVariances : Tensor.f64,
    transitionMatrix : Tensor.f64,
    stationaryProbs : Tensor.f64,
    filteredProbs : Tensor.f64,
    predictedProbs : Tensor.f64,
    smoothedProbs : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real,
    converged : bool,
    iterations : int
  }

  val lim = StatsLimits.default
  val nan = 0.0 / 0.0
  val lnTwoPi = Math.ln (2.0 * Math.pi)
  val z975 = 1.959963984540054

  fun isInfReal (x : real) : bool =
    not (Real.isFinite x) andalso not (Real.isNan x)

  val translateBoundary = StatsInternal.translateBoundary

  (* ---- Small Dense Row-Major Matrix Helpers ---- *)

  fun vecZeros (n : int) : RealVector.vector =
    RealVector.tabulate (n, fn _ => 0.0)

  fun matEye (n : int) : RealVector.vector =
    RealVector.tabulate (n * n, fn idx =>
      let val i = idx div n val j = idx mod n
      in if i = j then 1.0 else 0.0 end)

  fun symmetrize (a : RealVector.vector, n : int) : RealVector.vector =
    if n <= 1 then a
    else
      RealVector.tabulate (n * n, fn idx =>
        let
          val i = idx div n
          val j = idx mod n
        in
          if i = j then RealVector.sub (a, idx)
          else 0.5 * (RealVector.sub (a, idx) + RealVector.sub (a, j * n + i))
        end)

  fun matAdd (a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length a, fn i =>
      RealVector.sub (a, i) + RealVector.sub (b, i))

  fun matSub (a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length a, fn i =>
      RealVector.sub (a, i) - RealVector.sub (b, i))

  fun matVec (a : RealVector.vector, r : int, c : int, x : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (r, fn i =>
      let
        val base = i * c
        fun loop (j, acc) =
          if j >= c then acc
          else loop (j + 1, acc + RealVector.sub (a, base + j) * RealVector.sub (x, j))
      in
        loop (0, 0.0)
      end)

  fun matTVec (a : RealVector.vector, r : int, c : int, x : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (c, fn j =>
      let
        fun loop (i, acc) =
          if i >= r then acc
          else loop (i + 1, acc + RealVector.sub (a, i * c + j) * RealVector.sub (x, i))
      in
        loop (0, 0.0)
      end)

  fun vecDot (x : RealVector.vector, y : RealVector.vector) : real =
    let
      val n = RealVector.length x
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + RealVector.sub (x, i) * RealVector.sub (y, i))
    in
      loop (0, 0.0)
    end

  fun matMul (a : RealVector.vector, rA : int, cA : int, b : RealVector.vector, cB : int) : RealVector.vector =
    if rA = 0 orelse cB = 0 then vecZeros (rA * cB)
    else
      let
        val out = RealArray.array (rA * cB, 0.0)
        fun loopI i =
          if i >= rA then ()
          else
            let
              val aOff = i * cA
              val oOff = i * cB
              fun loopJ j =
                if j >= cB then ()
                else
                  let
                    fun loopK (k, acc) =
                      if k >= cA then acc
                      else loopK (k + 1, acc + RealVector.sub (a, aOff + k) * RealVector.sub (b, k * cB + j))
                  in
                    RealArray.update (out, oOff + j, loopK (0, 0.0));
                    loopJ (j + 1)
                  end
            in
              loopJ 0; loopI (i + 1)
            end
        val () = loopI 0
      in
        RealArray.vector out
      end

  fun matMulABt (a : RealVector.vector, rA : int, cA : int, b : RealVector.vector, rB : int) : RealVector.vector =
    if rA = 0 orelse rB = 0 then vecZeros (rA * rB)
    else
      let
        val out = RealArray.array (rA * rB, 0.0)
        fun loopI i =
          if i >= rA then ()
          else
            let
              val aOff = i * cA
              val oOff = i * rB
              fun loopJ j =
                if j >= rB then ()
                else
                  let
                    val bOff = j * cA
                    fun loopK (k, acc) =
                      if k >= cA then acc
                      else loopK (k + 1, acc + RealVector.sub (a, aOff + k) * RealVector.sub (b, bOff + k))
                  in
                    RealArray.update (out, oOff + j, loopK (0, 0.0));
                    loopJ (j + 1)
                  end
            in
              loopJ 0; loopI (i + 1)
            end
        val () = loopI 0
      in
        RealArray.vector out
      end

  fun matMulAtB (a : RealVector.vector, rA : int, cA : int, b : RealVector.vector, cB : int) : RealVector.vector =
    if cA = 0 orelse cB = 0 then vecZeros (cA * cB)
    else
      let
        val out = RealArray.array (cA * cB, 0.0)
        fun loopI i =
          if i >= cA then ()
          else
            let
              val oOff = i * cB
              fun loopJ j =
                if j >= cB then ()
                else
                  let
                    fun loopK (k, acc) =
                      if k >= rA then acc
                      else loopK (k + 1, acc + RealVector.sub (a, k * cA + i) * RealVector.sub (b, k * cB + j))
                  in
                    RealArray.update (out, oOff + j, loopK (0, 0.0));
                    loopJ (j + 1)
                  end
            in
              loopJ 0; loopI (i + 1)
            end
        val () = loopI 0
      in
        RealArray.vector out
      end

  fun matTranspose (a : RealVector.vector, r : int, c : int) : RealVector.vector =
    RealVector.tabulate (r * c, fn idx =>
      let
        val i = idx div r
        val j = idx mod r
      in
        RealVector.sub (a, j * c + i)
      end)

  fun maxAbsMat (a : RealVector.vector) : real =
    let
      val n = RealVector.length a
      fun loop (i, m) =
        if i >= n then m
        else
          let val v = Real.abs (RealVector.sub (a, i))
          in loop (i + 1, if v > m then v else m) end
    in
      loop (0, 0.0)
    end

  fun maxDiag (a : RealVector.vector, n : int) : real =
    let
      fun loop (i, m) =
        if i >= n then m
        else
          let val v = RealVector.sub (a, i * n + i)
          in loop (i + 1, if v > m then v else m) end
    in
      loop (0, 0.0)
    end

  fun checkFiniteTensor (name : string, t : Tensor.f64) : RealVector.vector =
    let
      val v = Tensor.toRealVector t
      val n = RealVector.length v
      fun loop i =
        if i >= n then v
        else if Real.isFinite (RealVector.sub (v, i)) then loop (i + 1)
        else StatsError.fail (StatsError.NonFiniteInput, name ^ " contains non-finite entries")
    in
      loop 0
    end

  fun checkSymPsd (name : string, t : Tensor.f64, dim : int) : RealVector.vector =
    let
      val _ =
        if Tensor.shape t <> [dim, dim] then
          StatsError.fail (StatsError.ShapeMismatch, name ^ " shape mismatch")
        else ()
      val v = checkFiniteTensor (name, t)
    in
      if dim = 0 then v
      else
        let
          fun checkSym (i, j) =
            if i >= dim then ()
            else if j >= dim then checkSym (i + 1, i + 2)
            else
              let
                val aij = RealVector.sub (v, i * dim + j)
                val aji = RealVector.sub (v, j * dim + i)
                val tol = 1.0e~8 * (1.0 + Real.abs aij + Real.abs aji)
              in
                if Real.abs (aij - aji) > tol then
                  StatsError.fail (StatsError.InvalidInput, name ^ " must be symmetric")
                else checkSym (i, j + 1)
              end
          val () = checkSym (0, 1)
          val s = symmetrize (v, dim)
          val {values, ...} = Lapack.eigh {uplo = Lapack.Lower} (Tensor.fromRealVector ([dim, dim], s))
          val eigs = Tensor.toRealVector values
          val maxAbs = Real.max (1.0, Real.max (Real.abs (RealVector.sub (eigs, 0)),
                                                Real.abs (RealVector.sub (eigs, dim - 1))))
          fun checkEigs i =
            if i >= dim then ()
            else if RealVector.sub (eigs, i) < ~1.0e~8 * maxAbs then
              StatsError.fail (StatsError.SingularMatrix, name ^ " must be positive semidefinite")
            else checkEigs (i + 1)
          val () = checkEigs 0
        in
          s
        end
    end

  (* Cholesky solve for small symmetric PD matrix `f` `[k, k]`:
     returns `(logDetF, invF_times_bMat, invF)` where `bMat` is `[k, cols]`. *)
  fun cholSolveMulti (f : RealVector.vector, k : int, bMat : RealVector.vector, cols : int)
      : real * RealVector.vector * RealVector.vector =
    if k = 1 then
      let
        val f0 = RealVector.sub (f, 0)
      in
        if not (Real.isFinite f0) orelse f0 <= 0.0 then
          StatsError.fail (StatsError.SingularMatrix, "innovation covariance F_t is singular or non-positive")
        else
          let
            val invF0 = 1.0 / f0
            val sol = RealVector.tabulate (cols, fn j => RealVector.sub (bMat, j) * invF0)
          in
            (Math.ln f0, sol, RealVector.fromList [invF0])
          end
      end
    else
      let
        val fSym = symmetrize (f, k)
        val lTensor =
          (Lapack.cholesky {uplo = Lapack.Lower} (Tensor.fromRealVector ([k, k], fSym)))
          handle TensorError.TensorError _ =>
            StatsError.fail (StatsError.SingularMatrix, "innovation covariance F_t is singular or not positive definite")
        val lVec = Tensor.toRealVector lTensor
        fun sumLogDiag (i, acc) =
          if i >= k then 2.0 * acc
          else
            let val d = RealVector.sub (lVec, i * k + i)
            in
              if not (Real.isFinite d) orelse d <= 0.0 then
                StatsError.fail (StatsError.SingularMatrix, "innovation covariance F_t has non-positive Cholesky pivot")
              else sumLogDiag (i + 1, acc + Math.ln d)
            end
        val logDet = sumLogDiag (0, 0.0)
        val bTensor = Tensor.fromRealVector ([k, cols], bMat)
        val solTensor = Lapack.choleskySolve {uplo = Lapack.Lower} (lTensor, bTensor)
        val invFTensor = Lapack.choleskyInv {uplo = Lapack.Lower} lTensor
      in
        (logDet, Tensor.toRealVector solTensor, symmetrize (Tensor.toRealVector invFTensor, k))
      end

  (* PSD matrix square root `B` (`n x n`) such that `B B^T = Sigma` *)
  fun psdSqrtFactor (sigma : RealVector.vector, n : int) : RealVector.vector =
    if n = 0 then vecZeros 0
    else if n = 1 then
      let val s0 = RealVector.sub (sigma, 0)
      in RealVector.fromList [if s0 > 0.0 then Math.sqrt s0 else 0.0] end
    else
      let
        val sym = symmetrize (sigma, n)
        val cholOpt =
          SOME (Lapack.cholesky {uplo = Lapack.Lower} (Tensor.fromRealVector ([n, n], sym)))
          handle TensorError.TensorError _ => NONE
      in
        case cholOpt of
          SOME lT => Tensor.toRealVector lT
        | NONE =>
            let
              val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} (Tensor.fromRealVector ([n, n], sym))
              val eigs = Tensor.toRealVector values
              val vecs = Tensor.toRealVector vectors
            in
              RealVector.tabulate (n * n, fn idx =>
                let
                  val i = idx div n
                  val j = idx mod n
                  val lam = RealVector.sub (eigs, j)
                  val s = if lam > 0.0 then Math.sqrt lam else 0.0
                in
                  RealVector.sub (vecs, i * n + j) * s
                end)
            end
      end

  (* ---- Validated Internal SSM Representation ---- *)

  datatype 'a tv_arr =
      TvConst of 'a
    | TvVec of 'a vector

  fun getAt (tv : 'a tv_arr, t : int) : 'a =
    case tv of
      TvConst x => x
    | TvVec v => Vector.sub (v, t)

  type validated_ssm = {
    n : int,
    m : int,
    p : int,
    r : int,
    Z : RealVector.vector tv_arr,
    T : RealVector.vector tv_arr,
    R : RealVector.vector tv_arr,
    Q : RealVector.vector tv_arr,
    H : RealVector.vector tv_arr,
    d : RealVector.vector tv_arr,
    c : RealVector.vector tv_arr,
    a1 : RealVector.vector,
    P1 : RealVector.vector,
    diffuse : bool,
    y : RealVector.vector,       (* [n * p], NaN allowed for missing *)
    obsIndices : int list vector (* per t: observed indices in 0..p-1 *)
  }

  fun validateSsm (spec : ssm_spec, yTensor : Tensor.f64) : validated_ssm =
    let
      val a1Shape = Tensor.shape (#a1 spec)
      val m =
        case a1Shape of
          [mm] =>
            if mm <= 0 then StatsError.fail (StatsError.ShapeMismatch, "a1 must be non-empty")
            else if mm > #maxFeatures lim then StatsError.fail (StatsError.LimitExceeded, "state dimension exceeds maxFeatures")
            else mm
        | _ => StatsError.fail (StatsError.ShapeMismatch, "a1 must be rank-1 [m]")
      val a1Vec = checkFiniteTensor ("a1", #a1 spec)
      val P1Vec = checkSymPsd ("P1", #P1 spec, m)

      val zSample =
        case #Z spec of
          TimeInvariant t => t
        | TimeVarying v =>
            if Vector.length v = 0 then StatsError.fail (StatsError.EmptyData, "TimeVarying Z cannot be empty")
            else Vector.sub (v, 0)
      val p =
        case Tensor.shape zSample of
          [pp, mm] =>
            if mm <> m then StatsError.fail (StatsError.ShapeMismatch, "Z columns must match state dimension m")
            else if pp <= 0 then StatsError.fail (StatsError.ShapeMismatch, "observation dimension p must be >= 1")
            else if pp > #maxFeatures lim then StatsError.fail (StatsError.LimitExceeded, "observation dimension exceeds maxFeatures")
            else pp
        | _ => StatsError.fail (StatsError.ShapeMismatch, "Z must have shape [p, m]")

      val rSample =
        case #R spec of
          TimeInvariant t => t
        | TimeVarying v =>
            if Vector.length v = 0 then StatsError.fail (StatsError.EmptyData, "TimeVarying R cannot be empty")
            else Vector.sub (v, 0)
      val r =
        case Tensor.shape rSample of
          [mm, rr] =>
            if mm <> m then StatsError.fail (StatsError.ShapeMismatch, "R rows must match state dimension m")
            else if rr < 0 then StatsError.fail (StatsError.ShapeMismatch, "disturbance dimension r must be >= 0")
            else if rr > #maxFeatures lim then StatsError.fail (StatsError.LimitExceeded, "disturbance dimension exceeds maxFeatures")
            else rr
        | _ => StatsError.fail (StatsError.ShapeMismatch, "R must have shape [m, r]")

      val (n, yFlat) =
        case Tensor.shape yTensor of
          [nn] =>
            if p <> 1 then
              StatsError.fail (StatsError.ShapeMismatch, "1D y requires observation dimension p = 1")
            else if nn = 0 then
              StatsError.fail (StatsError.EmptyData, "observation tensor y is empty")
            else if nn > #maxSamples lim then
              StatsError.fail (StatsError.LimitExceeded, "sample count exceeds maxSamples")
            else (nn, Tensor.toRealVector yTensor)
        | [nn, pp] =>
            if pp <> p then
              StatsError.fail (StatsError.ShapeMismatch, "y columns must match observation dimension p")
            else if nn = 0 then
              StatsError.fail (StatsError.EmptyData, "observation tensor y is empty")
            else if nn > #maxSamples lim then
              StatsError.fail (StatsError.LimitExceeded, "sample count exceeds maxSamples")
            else (nn, Tensor.toRealVector yTensor)
        | _ => StatsError.fail (StatsError.ShapeMismatch, "y must have shape [n, p] (or [n] when p = 1)")

      (* Reject +/-Inf in y; NaN in y represents missing observation components *)
      val yLen = RealVector.length yFlat
      val () =
        let
          fun checkY i =
            if i >= yLen then ()
            else
              let val v = RealVector.sub (yFlat, i)
              in
                if isInfReal v then
                  StatsError.fail (StatsError.NonFiniteInput, "y contains infinite (+/-Inf) entry")
                else checkY (i + 1)
              end
        in
          checkY 0
        end

      val obsIndices =
        Vector.tabulate (n, fn t =>
          let
            val off = t * p
            fun collect (j, acc) =
              if j < 0 then acc
              else if Real.isNan (RealVector.sub (yFlat, off + j)) then collect (j - 1, acc)
              else collect (j - 1, j :: acc)
          in
            collect (p - 1, [])
          end)

      fun checkMatTv (name : string, expShape : int list, symPsd : int option, tv : Tensor.f64 tv)
          : RealVector.vector tv_arr =
        let
          fun checkOne (t : Tensor.f64) : RealVector.vector =
            if Tensor.shape t <> expShape then
              StatsError.fail (StatsError.ShapeMismatch, name ^ " shape mismatch")
            else
              case symPsd of
                SOME dim => checkSymPsd (name, t, dim)
              | NONE => checkFiniteTensor (name, t)
        in
          case tv of
            TimeInvariant t => TvConst (checkOne t)
          | TimeVarying v =>
              if Vector.length v <> n then
                StatsError.fail (StatsError.ShapeMismatch, name ^ " TimeVarying length must equal n")
              else TvVec (Vector.map checkOne v)
        end

      val zArr = checkMatTv ("Z", [p, m], NONE, #Z spec)
      val tArr = checkMatTv ("T", [m, m], NONE, #T spec)
      val rArr = checkMatTv ("R", [m, r], NONE, #R spec)
      val qArr = checkMatTv ("Q", [r, r], SOME r, #Q spec)
      val hArr = checkMatTv ("H", [p, p], SOME p, #H spec)

      val dArr =
        case #d spec of
          NONE => TvConst (vecZeros p)
        | SOME dtv => checkMatTv ("d", [p], NONE, dtv)
      val cArr =
        case #c spec of
          NONE => TvConst (vecZeros m)
        | SOME ctv => checkMatTv ("c", [m], NONE, ctv)
    in
      {
        n = n, m = m, p = p, r = r,
        Z = zArr, T = tArr, R = rArr, Q = qArr, H = hArr, d = dArr, c = cArr,
        a1 = a1Vec, P1 = P1Vec, diffuse = #diffuse spec,
        y = yFlat, obsIndices = obsIndices
      }
    end

  (* ---- Sub-Matrix Extraction Helpers ---- *)

  fun extractSubVec (v : RealVector.vector, idxs : int list) : RealVector.vector =
    RealVector.fromList (List.map (fn i => RealVector.sub (v, i)) idxs)

  fun extractSubRows (mat : RealVector.vector, cols : int, idxs : int list) : RealVector.vector =
    let
      val pt = List.length idxs
      val arr = RealArray.array (pt * cols, 0.0)
      fun fillRows (_, []) = ()
        | fillRows (rIdx, row :: rest) =
            let
              val srcOff = row * cols
              val dstOff = rIdx * cols
              fun copyCols j =
                if j >= cols then ()
                else (RealArray.update (arr, dstOff + j, RealVector.sub (mat, srcOff + j));
                      copyCols (j + 1))
            in
              copyCols 0;
              fillRows (rIdx + 1, rest)
            end
      val () = fillRows (0, idxs)
    in
      RealArray.vector arr
    end

  fun extractSubCols (mat : RealVector.vector, rows : int, origCols : int, idxs : int list) : RealVector.vector =
    let
      val pt = List.length idxs
      val idxVec = Vector.fromList idxs
    in
      RealVector.tabulate (rows * pt, fn k =>
        let
          val i = k div pt
          val j = k mod pt
          val origJ = Vector.sub (idxVec, j)
        in
          RealVector.sub (mat, i * origCols + origJ)
        end)
    end

  fun extractSubSquare (mat : RealVector.vector, dim : int, idxs : int list) : RealVector.vector =
    let
      val pt = List.length idxs
      val idxVec = Vector.fromList idxs
    in
      RealVector.tabulate (pt * pt, fn k =>
        let
          val i = k div pt
          val j = k mod pt
          val oi = Vector.sub (idxVec, i)
          val oj = Vector.sub (idxVec, j)
        in
          RealVector.sub (mat, oi * dim + oj)
        end)
    end

  (* ---- Internal Kalman Filter (saves step records for RTS Smoother) ---- *)

  type diffuse_scalar_step = {
    z : RealVector.vector,     (* [m] *)
    v : real,
    fInf : real,
    fStar : real,
    kInf : RealVector.vector,  (* [m] *)
    kStar : RealVector.vector, (* [m] *)
    isDiffuse : bool
  }

  datatype step_record =
      StepMissing
    | StepRegular of {
        obs : int list,
        pt : int,
        zSub : RealVector.vector,   (* [pt, m] *)
        hSub : RealVector.vector,   (* [pt, pt] *)
        vSub : RealVector.vector,   (* [pt] *)
        kGain : RealVector.vector,  (* [m, pt] *)
        aMat : RealVector.vector,   (* [m, m] = I - K Z *)
        invF : RealVector.vector,   (* [pt, pt] *)
        invFv : RealVector.vector,  (* [pt] *)
        invFZ : RealVector.vector   (* [pt, m] *)
      }
    | StepDiffuse of {
        obs : int list,
        pt : int,
        uRot : RealVector.vector,   (* [pt, pt] *)
        scalars : diffuse_scalar_step list
      }

  fun runFilterInternal (ssm : validated_ssm)
      : kalman_result * step_record vector =
    let
      val n = #n ssm
      val m = #m ssm
      val p = #p ssm
      val r = #r ssm
      val eyeM = matEye m

      val filtStatesArr = RealArray.array (n * m, 0.0)
      val filtCovArr = RealArray.array (n * m * m, 0.0)
      val predStatesArr = RealArray.array (n * m, 0.0)
      val predCovArr = RealArray.array (n * m * m, 0.0)
      val predInfCovArr = RealArray.array (n * m * m, 0.0)
      val innovArr = RealArray.array (n * p, 0.0)
      val innovCovArr = RealArray.array (n * p * p, 0.0)
      val llTermsArr = RealArray.array (n, 0.0)
      val obsMaskArr = Array.array (n * p, false)
      val stepRecsArr = Array.array (n, StepMissing)

      fun copyToArr (dst : RealArray.array, off : int, src : RealVector.vector) =
        let
          val len = RealVector.length src
          fun loop i =
            if i >= len then ()
            else (RealArray.update (dst, off + i, RealVector.sub (src, i)); loop (i + 1))
        in
          loop 0
        end

      val (initPStar, initPInf, initDiffuse) =
        if #diffuse ssm then
          let
            val pInf0 = #P1 ssm
            val mDiag = maxDiag (pInf0, m)
          in
            if mDiag <= 0.0 then (vecZeros (m * m), vecZeros (m * m), false)
            else (vecZeros (m * m), pInf0, true)
          end
        else (#P1 ssm, vecZeros (m * m), false)

      fun outerLoop (t : int, aCur : RealVector.vector, pStarCur : RealVector.vector,
                     pInfCur : RealVector.vector, inDiffuse : bool,
                     llAcc : real, diffSteps : int)
          : real * int * RealVector.vector * RealVector.vector =
        if t >= n then (llAcc, diffSteps, aCur, pStarCur)
        else
          let
            val () = copyToArr (predStatesArr, t * m, aCur)
            val () = copyToArr (predCovArr, t * m * m, pStarCur)
            val () = copyToArr (predInfCovArr, t * m * m, pInfCur)

            val Zt = getAt (#Z ssm, t)
            val Tt = getAt (#T ssm, t)
            val Rt = getAt (#R ssm, t)
            val Qt = getAt (#Q ssm, t)
            val Ht = getAt (#H ssm, t)
            val dt = getAt (#d ssm, t)
            val ct = getAt (#c ssm, t)

            val obs = Vector.sub (#obsIndices ssm, t)
            val pt = List.length obs
            val () =
              List.app (fn j => Array.update (obsMaskArr, t * p + j, true)) obs

            (* Full innovation covariance F_t = Z_t P_* Z_t^T + H_t *)
            val ZP = matMul (Zt, p, m, pStarCur, m)
            val FtFull = symmetrize (matAdd (matMulABt (ZP, p, m, Zt, p), Ht), p)
            val () = copyToArr (innovCovArr, t * p * p, FtFull)

            val (aUpd, pStarUpd, pInfUpd, llT, sRec, nextDiffSteps) =
              if pt = 0 then
                (aCur, pStarCur, pInfCur, 0.0, StepMissing,
                 if inDiffuse then diffSteps + 1 else diffSteps)
              else if not inDiffuse then
                let
                  val ySub =
                    RealVector.fromList (List.map (fn j => RealVector.sub (#y ssm, t * p + j)) obs)
                  val dSub = extractSubVec (dt, obs)
                  val zSub = extractSubRows (Zt, m, obs)
                  val hSub = extractSubSquare (Ht, p, obs)
                  val predYSub = matAdd (matVec (zSub, pt, m, aCur), dSub)
                  val vSub = matSub (ySub, predYSub)

                  (* Store innovations at observed indices (0.0 at missing) *)
                  val () =
                    let
                      fun putV (_, []) = ()
                        | putV (k, j :: rest) =
                            (RealArray.update (innovArr, t * p + j, RealVector.sub (vSub, k));
                             putV (k + 1, rest))
                    in
                      putV (0, obs)
                    end

                  val zpSub = matMul (zSub, pt, m, pStarCur, m) (* [pt, m] *)
                  val fSub = symmetrize (matAdd (matMulABt (zpSub, pt, m, zSub, pt), hSub), pt)

                  (* Build [vSub | zpSub | zSub] of shape [pt, 1 + m + m] to solve all at once *)
                  val rhsCols = 1 + m + m
                  val rhs =
                    RealVector.tabulate (pt * rhsCols, fn idx =>
                      let
                        val i = idx div rhsCols
                        val col = idx mod rhsCols
                      in
                        if col = 0 then RealVector.sub (vSub, i)
                        else if col <= m then RealVector.sub (zpSub, i * m + (col - 1))
                        else RealVector.sub (zSub, i * m + (col - 1 - m))
                      end)
                  val (logDetF, solAll, invF) = cholSolveMulti (fSub, pt, rhs, rhsCols)
                  val invFv = RealVector.tabulate (pt, fn i => RealVector.sub (solAll, i * rhsCols))
                  val kTrans = RealVector.tabulate (pt * m, fn idx =>
                    let val i = idx div m val j = idx mod m
                    in RealVector.sub (solAll, i * rhsCols + 1 + j) end)
                  val invFZ = RealVector.tabulate (pt * m, fn idx =>
                    let val i = idx div m val j = idx mod m
                    in RealVector.sub (solAll, i * rhsCols + 1 + m + j) end)

                  val kGain = matTranspose (kTrans, pt, m) (* [m, pt] *)
                  val aNew = matAdd (aCur, matVec (kGain, m, pt, vSub))

                  (* Joseph-stabilized covariance update:
                     P_{t|t} = A P_{t|t-1} A^T + K H K^T where A = I - K Z *)
                  val kz = matMul (kGain, m, pt, zSub, m)
                  val aMat = matSub (eyeM, kz)
                  val ap = matMul (aMat, m, m, pStarCur, m)
                  val term1 = matMulABt (ap, m, m, aMat, m)
                  val kh = matMul (kGain, m, pt, hSub, pt)
                  val term2 = matMulABt (kh, m, pt, kGain, m)
                  val pNew = symmetrize (matAdd (term1, term2), m)

                  val quad = vecDot (vSub, invFv)
                  val ll = ~0.5 * (Real.fromInt pt * lnTwoPi + logDetF + quad)
                  val rec0 = StepRegular {
                    obs = obs, pt = pt,
                    zSub = zSub, hSub = hSub, vSub = vSub,
                    kGain = kGain, aMat = aMat,
                    invF = invF, invFv = invFv, invFZ = invFZ
                  }
                in
                  (aNew, pNew, pInfCur, ll, rec0, diffSteps)
                end
              else
                (* Exact diffuse step: diagonalize H_sub -> sequential scalar updates *)
                let
                  val ySub =
                    RealVector.fromList (List.map (fn j => RealVector.sub (#y ssm, t * p + j)) obs)
                  val dSub = extractSubVec (dt, obs)
                  val zSub = extractSubRows (Zt, m, obs)
                  val hSub = extractSubSquare (Ht, p, obs)

                  val predYSub = matAdd (matVec (zSub, pt, m, aCur), dSub)
                  val vRaw = matSub (ySub, predYSub)
                  val () =
                    let
                      fun putV (_, []) = ()
                        | putV (k, j :: rest) =
                            (RealArray.update (innovArr, t * p + j, RealVector.sub (vRaw, k));
                             putV (k + 1, rest))
                    in
                      putV (0, obs)
                    end

                  val (uRot, lamVec) =
                    if pt = 1 then
                      (RealVector.fromList [1.0], hSub)
                    else
                      let
                        val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} (Tensor.fromRealVector ([pt, pt], hSub))
                        val eigs = Tensor.toRealVector values
                        val vecs = Tensor.toRealVector vectors
                      in
                        (vecs, RealVector.map (fn x => if x > 0.0 then x else 0.0) eigs)
                      end

                  val yRot = matTVec (uRot, pt, pt, ySub)
                  val dRot = matTVec (uRot, pt, pt, dSub)
                  val zRot = matMulAtB (uRot, pt, pt, zSub, m) (* [pt, m] *)

                  fun scalarLoop (j : int, aS : RealVector.vector, pSS : RealVector.vector,
                                  pIS : RealVector.vector, llS : real, revRecs : diffuse_scalar_step list)
                      : RealVector.vector * RealVector.vector * RealVector.vector * real * diffuse_scalar_step list =
                    if j >= pt then (aS, pSS, pIS, llS, List.rev revRecs)
                    else
                      let
                        val z = RealVector.tabulate (m, fn k => RealVector.sub (zRot, j * m + k))
                        val hj = RealVector.sub (lamVec, j)
                        val v = RealVector.sub (yRot, j) - vecDot (z, aS) - RealVector.sub (dRot, j)
                        val kInf = matVec (pIS, m, m, z)
                        val kStar = matVec (pSS, m, m, z)
                        val fInf = vecDot (z, kInf)
                        val fStar = vecDot (z, kStar) + hj
                        val zNorm2 = vecDot (z, z)
                        val curInfScale = maxDiag (pIS, m)
                        val infTol = 1.0e~11 * curInfScale * Real.max (1.0e~30, zNorm2)
                        val starScale = Real.max (1.0e~300, maxDiag (pSS, m) * zNorm2 + hj)
                        val starTol = 1.0e~15 * starScale
                      in
                        if curInfScale > 0.0 andalso fInf > infTol then
                          let
                            val invFInf = 1.0 / fInf
                            val aNext = RealVector.tabulate (m, fn i =>
                              RealVector.sub (aS, i) + (v * invFInf) * RealVector.sub (kInf, i))
                            (* L^(0) = I - kInf * z / fInf *)
                            val l0 = RealVector.tabulate (m * m, fn idx =>
                              let val rI = idx div m val cJ = idx mod m
                              in (if rI = cJ then 1.0 else 0.0) - RealVector.sub (kInf, rI) * RealVector.sub (z, cJ) * invFInf end)
                            val pInfNextRaw = matMulABt (matMul (l0, m, m, pIS, m), m, m, l0, m)
                            val pInfNext0 = symmetrize (pInfNextRaw, m)
                            val pInfNext =
                              if maxDiag (pInfNext0, m) <= 1.0e~12 * curInfScale then vecZeros (m * m)
                              else pInfNext0
                            (* P_* <- P_* + (f_*/f_inf^2) kInf kInf^T - (1/f_inf)(kInf kStar^T + kStar kInf^T) *)
                            val invFInf2 = invFInf * invFInf
                            val pStarNext = symmetrize (
                              RealVector.tabulate (m * m, fn idx =>
                                let
                                  val rI = idx div m val cJ = idx mod m
                                  val kiI = RealVector.sub (kInf, rI)
                                  val kiJ = RealVector.sub (kInf, cJ)
                                  val ksI = RealVector.sub (kStar, rI)
                                  val ksJ = RealVector.sub (kStar, cJ)
                                in
                                  RealVector.sub (pSS, idx)
                                  + fStar * invFInf2 * kiI * kiJ
                                  - invFInf * (kiI * ksJ + ksI * kiJ)
                                end), m)
                            val llInc = ~0.5 * Math.ln fInf
                            val sStep = {
                              z = z, v = v, fInf = fInf, fStar = fStar,
                              kInf = kInf, kStar = kStar, isDiffuse = true
                            }
                          in
                            scalarLoop (j + 1, aNext, pStarNext, pInfNext, llS + llInc, sStep :: revRecs)
                          end
                        else if fStar > 0.0 andalso fStar > starTol then
                          let
                            val invFStar = 1.0 / fStar
                            val aNext = RealVector.tabulate (m, fn i =>
                              RealVector.sub (aS, i) + (v * invFStar) * RealVector.sub (kStar, i))
                            (* Joseph update for P_* *)
                            val lStar = RealVector.tabulate (m * m, fn idx =>
                              let val rI = idx div m val cJ = idx mod m
                              in (if rI = cJ then 1.0 else 0.0) - RealVector.sub (kStar, rI) * RealVector.sub (z, cJ) * invFStar end)
                            val term1 = matMulABt (matMul (lStar, m, m, pSS, m), m, m, lStar, m)
                            val invFStar2 = invFStar * invFStar
                            val pStarNext = symmetrize (
                              RealVector.tabulate (m * m, fn idx =>
                                let
                                  val rI = idx div m val cJ = idx mod m
                                in
                                  RealVector.sub (term1, idx)
                                  + hj * invFStar2 * RealVector.sub (kStar, rI) * RealVector.sub (kStar, cJ)
                                end), m)
                            val llInc = ~0.5 * (lnTwoPi + Math.ln fStar + v * v * invFStar)
                            val sStep = {
                              z = z, v = v, fInf = 0.0, fStar = fStar,
                              kInf = vecZeros m, kStar = kStar, isDiffuse = false
                            }
                          in
                            scalarLoop (j + 1, aNext, pStarNext, pIS, llS + llInc, sStep :: revRecs)
                          end
                        else
                          let
                            val vScale = Real.max (1.0, Real.abs (RealVector.sub (yRot, j)) + Real.abs (RealVector.sub (dRot, j)))
                          in
                            if Real.abs v > 1.0e~9 * vScale then
                              StatsError.fail (StatsError.SingularMatrix, "singular scalar observation covariance with non-zero innovation")
                            else
                              let
                                val sStep = {
                                  z = z, v = 0.0, fInf = 0.0, fStar = 0.0,
                                  kInf = vecZeros m, kStar = vecZeros m, isDiffuse = false
                                }
                              in
                                scalarLoop (j + 1, aS, pSS, pIS, llS, sStep :: revRecs)
                              end
                          end
                      end

                  val (aNew, pStarNew, pInfNew, ll, scalarSteps) =
                    scalarLoop (0, aCur, pStarCur, pInfCur, 0.0, [])
                  val rec0 = StepDiffuse {obs = obs, pt = pt, uRot = uRot, scalars = scalarSteps}
                in
                  (aNew, pStarNew, pInfNew, ll, rec0, diffSteps + 1)
                end

            val () = copyToArr (filtStatesArr, t * m, aUpd)
            val () = copyToArr (filtCovArr, t * m * m, pStarUpd)
            val () = RealArray.update (llTermsArr, t, llT)
            val () = Array.update (stepRecsArr, t, sRec)

            (* Time prediction: a_{t+1|t} = T_t a_{t|t} + c_t, P_{t+1|t} = T_t P_{t|t} T_t^T + R_t Q_t R_t^T *)
            val aPredNext = matAdd (matVec (Tt, m, m, aUpd), ct)
            val rq = if r = 0 then vecZeros (m * m)
                     else matMulABt (matMul (Rt, m, r, Qt, r), m, r, Rt, m)
            val tp = matMul (Tt, m, m, pStarUpd, m)
            val pStarPredNext = symmetrize (matAdd (matMulABt (tp, m, m, Tt, m), rq), m)

            val (pInfPredNext, nextInDiffuse) =
              if not inDiffuse then (pInfUpd, false)
              else
                let
                  val updScale = maxDiag (pInfUpd, m)
                in
                  if updScale <= 0.0 then (vecZeros (m * m), false)
                  else
                    let
                      val pInfRaw = symmetrize (matMulABt (matMul (Tt, m, m, pInfUpd, m), m, m, Tt, m), m)
                      val tNorm = maxAbsMat Tt
                      val rawTol = 1.0e~14 * updScale * Real.max (1.0e~300, tNorm * tNorm)
                    in
                      if maxDiag (pInfRaw, m) <= rawTol then
                        (vecZeros (m * m), false)
                      else
                        (pInfRaw, true)
                    end
                end
          in
            outerLoop (t + 1, aPredNext, pStarPredNext, pInfPredNext,
                       nextInDiffuse, llAcc + llT, nextDiffSteps)
          end

      val (totalLl, totalDiffSteps, forecastA, forecastP) =
        outerLoop (0, #a1 ssm, initPStar, initPInf, initDiffuse, 0.0, 0)

      val maskList = List.tabulate (n * p, fn i => Array.sub (obsMaskArr, i))
      val res : kalman_result = {
        filteredStates = Tensor.fromRealVector ([n, m], RealArray.vector filtStatesArr),
        filteredCov = Tensor.fromRealVector ([n, m, m], RealArray.vector filtCovArr),
        predictedStates = Tensor.fromRealVector ([n, m], RealArray.vector predStatesArr),
        predictedCov = Tensor.fromRealVector ([n, m, m], RealArray.vector predCovArr),
        predictedInfCov = Tensor.fromRealVector ([n, m, m], RealArray.vector predInfCovArr),
        innovations = Tensor.fromRealVector ([n, p], RealArray.vector innovArr),
        innovationCov = Tensor.fromRealVector ([n, p, p], RealArray.vector innovCovArr),
        obsMask = Tensor.fromList TensorDtype.bool ([n, p], maskList),
        logLik = totalLl,
        logLikTerms = Tensor.fromRealVector ([n], RealArray.vector llTermsArr),
        diffuseSteps = totalDiffSteps,
        forecastState = Tensor.fromRealVector ([m], forecastA),
        forecastCov = Tensor.fromRealVector ([m, m], forecastP)
      }
    in
      (res, Array.vector stepRecsArr)
    end

  fun kalmanFilter (spec : ssm_spec) (y : Tensor.f64) : kalman_result =
    translateBoundary (fn () =>
      let
        val ssm = validateSsm (spec, y)
        val (res, _) = runFilterInternal ssm
      in
        res
      end)

  (* ---- RTS State & Durbin-Koopman Disturbance Smoother ---- *)

  fun runSmootherInternal (ssm : validated_ssm) : smooth_result =
    let
      val (kRes, stepRecs) = runFilterInternal ssm
      val n = #n ssm
      val m = #m ssm
      val p = #p ssm
      val r = #r ssm

      val filtCovs = Tensor.toRealVector (#filteredCov kRes)
      val predStates = Tensor.toRealVector (#predictedStates kRes)
      val predCovs = Tensor.toRealVector (#predictedCov kRes)
      val predInfCovs = Tensor.toRealVector (#predictedInfCov kRes)

      val smStatesArr = RealArray.array (n * m, 0.0)
      val smCovArr = RealArray.array (n * m * m, 0.0)
      val smEtaArr = RealArray.array (n * r, 0.0)
      val smEtaCovArr = RealArray.array (n * r * r, 0.0)
      val smEpsArr = RealArray.array (n * p, 0.0)
      val smEpsCovArr = RealArray.array (n * p * p, 0.0)

      fun copySlice (src : RealVector.vector, off : int, len : int) : RealVector.vector =
        RealVector.tabulate (len, fn i => RealVector.sub (src, off + i))

      fun copyToArr (dst : RealArray.array, off : int, src : RealVector.vector) =
        let
          val len = RealVector.length src
          fun loop i =
            if i >= len then ()
            else (RealArray.update (dst, off + i, RealVector.sub (src, i)); loop (i + 1))
        in
          loop 0
        end

      fun scatterVec (arr : RealArray.array, base : int, idxs : int list, v : RealVector.vector) =
        let
          fun loop (_, []) = ()
            | loop (k, idx :: rest) =
                (RealArray.update (arr, base + idx, RealVector.sub (v, k));
                 loop (k + 1, rest))
        in
          loop (0, idxs)
        end

      fun backLoop (t : int,
                    r0 : RealVector.vector, r1 : RealVector.vector,
                    n0 : RealVector.vector, n1 : RealVector.vector, n2 : RealVector.vector) : unit =
        if t < 0 then ()
        else
          let
            val Tt = getAt (#T ssm, t)
            val Rt = getAt (#R ssm, t)
            val Qt = getAt (#Q ssm, t)
            val Ht = getAt (#H ssm, t)

            (* 1. State disturbance eta_t = Q_t R_t^T r_t *)
            val () =
              if r > 0 then
                let
                  val qRt = matMulABt (Qt, r, r, Rt, m) (* [r, m] *)
                  val etaHat = matVec (qRt, r, m, r0)
                  val qRtN0 = matMul (qRt, r, m, n0, m)
                  val etaCov = symmetrize (matSub (Qt, matMulABt (qRtN0, r, m, qRt, r)), r)
                in
                  copyToArr (smEtaArr, t * r, etaHat);
                  copyToArr (smEtaCovArr, t * r * r, etaCov)
                end
              else ()

            (* 2. Pull (r, N) backward across T_t *)
            val r0T = matTVec (Tt, m, m, r0)
            val n0T = symmetrize (matMul (matMulAtB (Tt, m, m, n0, m), m, m, Tt, m), m)

            val sRec = Vector.sub (stepRecs, t)
            val isDiffuseStep =
              case sRec of
                StepDiffuse _ => true
              | _ => (t < #diffuseSteps kRes)

            val (r1T, n1T, n2T) =
              if isDiffuseStep then
                (matTVec (Tt, m, m, r1),
                 matMul (matMulAtB (Tt, m, m, n1, m), m, m, Tt, m),
                 symmetrize (matMul (matMulAtB (Tt, m, m, n2, m), m, m, Tt, m), m))
              else (r1, n1, n2)

            (* 3. Backward observation update + observation disturbance eps_t *)
            val (r0New, r1New, n0New, n1New, n2New, epsHat, epsCov) =
              case sRec of
                StepMissing =>
                  (r0T, r1T, n0T, n1T, n2T, vecZeros p, Ht)
              | StepRegular {obs, pt, zSub, vSub, kGain, aMat, invF, invFv, invFZ, ...} =>
                  let
                    val uSub = matSub (invFv, matTVec (kGain, m, pt, r0T))
                    val ktN0 = matMulAtB (kGain, m, pt, n0T, m) (* [pt, m] *)
                    val dSub = symmetrize (matAdd (invF, matMul (ktN0, pt, m, kGain, pt)), pt)

                    val hColO = extractSubCols (Ht, p, p, obs) (* [p, pt] *)
                    val eHat = matVec (hColO, p, pt, uSub)
                    val hD = matMul (hColO, p, pt, dSub, pt)
                    val eCov = symmetrize (matSub (Ht, matMulABt (hD, p, pt, hColO, p)), p)

                    val r0Next = matAdd (matTVec (zSub, pt, m, invFv),
                                         matTVec (aMat, m, m, r0T))
                    val ztInvFZ = matMulAtB (zSub, pt, m, invFZ, m)
                    val atN0A = matMul (matMulAtB (aMat, m, m, n0T, m), m, m, aMat, m)
                    val n0Next = symmetrize (matAdd (ztInvFZ, atN0A), m)
                  in
                    (r0Next, r1T, n0Next, n1T, n2T, eHat, eCov)
                  end
              | StepDiffuse {obs, pt, uRot, scalars} =>
                  let
                    val sVec = Vector.fromList scalars
                    val uRotArr = RealArray.array (pt, 0.0)
                    val dRotArr = RealArray.array (pt * pt, 0.0)
                    val wColsArr = Array.array (pt, vecZeros m)

                    fun scalarBack (j : int,
                                    rr0 : RealVector.vector, rr1 : RealVector.vector,
                                    nn0 : RealVector.vector, nn1 : RealVector.vector, nn2 : RealVector.vector) =
                      if j < 0 then (rr0, rr1, nn0, nn1, nn2)
                      else
                        let
                          val {z, v, fInf, fStar, kInf, kStar, isDiffuse} = Vector.sub (sVec, j)
                        in
                          if isDiffuse then
                            let
                              val invFInf = 1.0 / fInf
                              val invFInf2 = invFInf * invFInf
                              val kEff = RealVector.map (fn x => x * invFInf) kInf
                              (* L0 = I - kInf z / fInf *)
                              val l0 = RealVector.tabulate (m * m, fn idx =>
                                let val ri = idx div m val cj = idx mod m
                                in (if ri = cj then 1.0 else 0.0) - RealVector.sub (kInf, ri) * RealVector.sub (z, cj) * invFInf end)
                              (* L1 = ((fStar * kInf - fInf * kStar) / fInf^2) z *)
                              val l1Coef = RealVector.tabulate (m, fn ri =>
                                (fStar * RealVector.sub (kInf, ri) - fInf * RealVector.sub (kStar, ri)) * invFInf2)
                              val l1 = RealVector.tabulate (m * m, fn idx =>
                                let val ri = idx div m val cj = idx mod m
                                in RealVector.sub (l1Coef, ri) * RealVector.sub (z, cj) end)
                              val l2 = RealVector.map (fn x => ~(fStar * invFInf) * x) l1

                              val uj = ~(vecDot (kEff, rr0))
                              val () = RealArray.update (uRotArr, j, uj)
                              val n0k = matVec (nn0, m, m, kEff)
                              val djj = vecDot (kEff, n0k)
                              val () = RealArray.update (dRotArr, j * pt + j, djj)

                              fun fillCross l =
                                if l >= pt then ()
                                else
                                  let
                                    val wl = Array.sub (wColsArr, l)
                                    val djl = ~(vecDot (kEff, wl))
                                  in
                                    RealArray.update (dRotArr, j * pt + l, djl);
                                    RealArray.update (dRotArr, l * pt + j, djl);
                                    Array.update (wColsArr, l, matTVec (l0, m, m, wl));
                                    fillCross (l + 1)
                                  end
                              val () = fillCross (j + 1)
                              val () = Array.update (wColsArr, j, matTVec (l0, m, m, RealVector.map ~ n0k))

                              val rr0Next = matTVec (l0, m, m, rr0)
                              val rr1Next =
                                RealVector.tabulate (m, fn i =>
                                  RealVector.sub (z, i) * v * invFInf
                                  + RealVector.sub (matTVec (l0, m, m, rr1), i)
                                  + RealVector.sub (matTVec (l1, m, m, rr0), i))

                              val l0tN0l0 = matMul (matMulAtB (l0, m, m, nn0, m), m, m, l0, m)
                              val l0tN1l0 = matMul (matMulAtB (l0, m, m, nn1, m), m, m, l0, m)
                              val l0tN0l1 = matMul (matMulAtB (l0, m, m, nn0, m), m, m, l1, m)
                              val l1tN0l0 = matTranspose (l0tN0l1, m, m)
                              val l0tN2l0 = matMul (matMulAtB (l0, m, m, nn2, m), m, m, l0, m)
                              val l1tN0l1 = matMul (matMulAtB (l1, m, m, nn0, m), m, m, l1, m)
                              val l0tN1l1 = matMul (matMulAtB (l0, m, m, nn1, m), m, m, l1, m)
                              val l1tN1l0 = matMul (matMulAtB (l1, m, m, nn1, m), m, m, l0, m)
                              val l0tN0l2 = matMul (matMulAtB (l0, m, m, nn0, m), m, m, l2, m)
                              val l2tN0l0 = matTranspose (l0tN0l2, m, m)

                              val nn0Next = symmetrize (l0tN0l0, m)
                              val nn1Next =
                                RealVector.tabulate (m * m, fn idx =>
                                  let val ri = idx div m val cj = idx mod m
                                  in
                                    RealVector.sub (z, ri) * RealVector.sub (z, cj) * invFInf
                                    + RealVector.sub (l0tN1l0, idx)
                                    + RealVector.sub (l0tN0l1, idx)
                                    + RealVector.sub (l1tN0l0, idx)
                                  end)
                              val nn2Next = symmetrize (
                                RealVector.tabulate (m * m, fn idx =>
                                  let val ri = idx div m val cj = idx mod m
                                  in
                                    ~(fStar * invFInf2) * RealVector.sub (z, ri) * RealVector.sub (z, cj)
                                    + RealVector.sub (l0tN2l0, idx)
                                    + RealVector.sub (l1tN0l1, idx)
                                    + RealVector.sub (l0tN1l1, idx)
                                    + RealVector.sub (l1tN1l0, idx)
                                    + RealVector.sub (l0tN0l2, idx)
                                    + RealVector.sub (l2tN0l0, idx)
                                  end), m)
                            in
                              scalarBack (j - 1, rr0Next, rr1Next, nn0Next, nn1Next, nn2Next)
                            end
                          else if fStar > 0.0 then
                            let
                              val invFStar = 1.0 / fStar
                              val kEff = RealVector.map (fn x => x * invFStar) kStar
                              val lStar = RealVector.tabulate (m * m, fn idx =>
                                let val ri = idx div m val cj = idx mod m
                                in (if ri = cj then 1.0 else 0.0) - RealVector.sub (kStar, ri) * RealVector.sub (z, cj) * invFStar end)

                              val uj = v * invFStar - vecDot (kEff, rr0)
                              val () = RealArray.update (uRotArr, j, uj)
                              val n0k = matVec (nn0, m, m, kEff)
                              val djj = invFStar + vecDot (kEff, n0k)
                              val () = RealArray.update (dRotArr, j * pt + j, djj)

                              fun fillCross l =
                                if l >= pt then ()
                                else
                                  let
                                    val wl = Array.sub (wColsArr, l)
                                    val djl = ~(vecDot (kEff, wl))
                                  in
                                    RealArray.update (dRotArr, j * pt + l, djl);
                                    RealArray.update (dRotArr, l * pt + j, djl);
                                    Array.update (wColsArr, l, matTVec (lStar, m, m, wl));
                                    fillCross (l + 1)
                                  end
                              val () = fillCross (j + 1)
                              val wj = RealVector.tabulate (m, fn i =>
                                RealVector.sub (matTVec (lStar, m, m, RealVector.map ~ n0k), i)
                                + invFStar * RealVector.sub (z, i))
                              val () = Array.update (wColsArr, j, wj)

                              val lStarT_r0 = matTVec (lStar, m, m, rr0)
                              val rr0Next = RealVector.tabulate (m, fn i =>
                                RealVector.sub (z, i) * v * invFStar + RealVector.sub (lStarT_r0, i))
                              val rr1Next = matTVec (lStar, m, m, rr1)

                              val lStN0lS = matMul (matMulAtB (lStar, m, m, nn0, m), m, m, lStar, m)
                              val nn0Next = symmetrize (
                                RealVector.tabulate (m * m, fn idx =>
                                  let val ri = idx div m val cj = idx mod m
                                  in RealVector.sub (z, ri) * RealVector.sub (z, cj) * invFStar + RealVector.sub (lStN0lS, idx) end), m)
                              val nn1Next = matMul (matMulAtB (lStar, m, m, nn1, m), m, m, lStar, m)
                              val nn2Next = symmetrize (matMul (matMulAtB (lStar, m, m, nn2, m), m, m, lStar, m), m)
                            in
                              scalarBack (j - 1, rr0Next, rr1Next, nn0Next, nn1Next, nn2Next)
                            end
                          else
                            scalarBack (j - 1, rr0, rr1, nn0, nn1, nn2)
                        end

                    val (r0Next, r1Next, n0Next, n1Next, n2Next) =
                      scalarBack (pt - 1, r0T, r1T, n0T, n1T, n2T)

                    val uRotVec = RealArray.vector uRotArr
                    val dRotVec = RealArray.vector dRotArr
                    val uSub = matVec (uRot, pt, pt, uRotVec)
                    val dSub = symmetrize (matMulABt (matMul (uRot, pt, pt, dRotVec, pt), pt, pt, uRot, pt), pt)

                    val hColO = extractSubCols (Ht, p, p, obs)
                    val eHat = matVec (hColO, p, pt, uSub)
                    val hD = matMul (hColO, p, pt, dSub, pt)
                    val eCov = symmetrize (matSub (Ht, matMulABt (hD, p, pt, hColO, p)), p)
                  in
                    (r0Next, r1Next, n0Next, n1Next, n2Next, eHat, eCov)
                  end

            val () = copyToArr (smEpsArr, t * p, epsHat)
            val () = copyToArr (smEpsCovArr, t * p * p, epsCov)

            (* 4. Smoothed state and covariance at time t *)
            val aPred = copySlice (predStates, t * m, m)
            val pStar = copySlice (predCovs, t * m * m, m * m)
            val pInf = copySlice (predInfCovs, t * m * m, m * m)

            val alphaHat =
              if isDiffuseStep then
                matAdd (aPred, matAdd (matVec (pStar, m, m, r0New), matVec (pInf, m, m, r1New)))
              else
                matAdd (aPred, matVec (pStar, m, m, r0New))

            val vSym =
              if not isDiffuseStep andalso t = n - 1 then
                copySlice (filtCovs, t * m * m, m * m)
              else if not isDiffuseStep then
                let
                  val pFilt = copySlice (filtCovs, t * m * m, m * m)
                  val pPredNext = copySlice (predCovs, (t + 1) * m * m, m * m)
                  val vNext = RealVector.tabulate (m * m, fn idx => RealArray.sub (smCovArr, (t + 1) * m * m + idx))
                  val pFiltTt = matMulABt (pFilt, m, m, Tt, m) (* [m, m] = P_{t|t} T_t^T *)
                  val jOpt =
                    let
                      val lT = Lapack.cholesky {uplo = Lapack.Lower} (Tensor.fromRealVector ([m, m], pPredNext))
                      (* Solve P_{t+1|t} X = (P_{t|t} T_t^T)^T = T_t P_{t|t} *)
                      val rhs = matTranspose (pFiltTt, m, m)
                      val sol = Lapack.choleskySolve {uplo = Lapack.Lower} (lT, Tensor.fromRealVector ([m, m], rhs))
                    in
                      SOME (matTranspose (Tensor.toRealVector sol, m, m))
                    end
                    handle TensorError.TensorError _ => NONE
                in
                  case jOpt of
                    SOME jMat =>
                      let
                        (* Joseph RTS: (I - J T) P_{t|t} (I - J T)^T + J (R Q R^T + V_{t+1}) J^T *)
                        val eyeM = matEye m
                        val iMinusJt = matSub (eyeM, matMul (jMat, m, m, Tt, m))
                        val term1 = matMulABt (matMul (iMinusJt, m, m, pFilt, m), m, m, iMinusJt, m)
                        val rq = if r = 0 then vecZeros (m * m)
                                 else matMulABt (matMul (Rt, m, r, Qt, r), m, r, Rt, m)
                        val inner = matAdd (rq, vNext)
                        val term2 = matMulABt (matMul (jMat, m, m, inner, m), m, m, jMat, m)
                      in
                        symmetrize (matAdd (term1, term2), m)
                      end
                  | NONE =>
                      let
                        val pStarN0PStar = matMul (matMul (pStar, m, m, n0New, m), m, m, pStar, m)
                      in
                        symmetrize (matSub (pStar, pStarN0PStar), m)
                      end
                end
              else
                let
                  val pStarN0PStar = matMul (matMul (pStar, m, m, n0New, m), m, m, pStar, m)
                  val pInfN1PStar = matMul (matMul (pInf, m, m, n1New, m), m, m, pStar, m)
                  val pStarN1tPInf = matTranspose (pInfN1PStar, m, m)
                  val pInfN2PInf = matMul (matMul (pInf, m, m, n2New, m), m, m, pInf, m)
                  val vRaw =
                    RealVector.tabulate (m * m, fn idx =>
                      RealVector.sub (pStar, idx)
                      - RealVector.sub (pStarN0PStar, idx)
                      - RealVector.sub (pInfN1PStar, idx)
                      - RealVector.sub (pStarN1tPInf, idx)
                      - RealVector.sub (pInfN2PInf, idx))
                in
                  symmetrize (vRaw, m)
                end

            val () = copyToArr (smStatesArr, t * m, alphaHat)
            val () = copyToArr (smCovArr, t * m * m, vSym)
          in
            backLoop (t - 1, r0New, r1New, n0New, n1New, n2New)
          end

      val zM = vecZeros m
      val zMM = vecZeros (m * m)
      val () = backLoop (n - 1, zM, zM, zMM, zMM, zMM)
      val _ = scatterVec
    in
      {
        filtered = kRes,
        smoothedStates = Tensor.fromRealVector ([n, m], RealArray.vector smStatesArr),
        smoothedCov = Tensor.fromRealVector ([n, m, m], RealArray.vector smCovArr),
        smoothedEta = Tensor.fromRealVector ([n, r], RealArray.vector smEtaArr),
        smoothedEtaCov = Tensor.fromRealVector ([n, r, r], RealArray.vector smEtaCovArr),
        smoothedEps = Tensor.fromRealVector ([n, p], RealArray.vector smEpsArr),
        smoothedEpsCov = Tensor.fromRealVector ([n, p, p], RealArray.vector smEpsCovArr),
        logLik = #logLik kRes
      }
    end

  fun rtsSmooth (spec : ssm_spec) (y : Tensor.f64) : smooth_result =
    translateBoundary (fn () =>
      let
        val ssm = validateSsm (spec, y)
      in
        runSmootherInternal ssm
      end)

  (* ---- Durbin-Koopman Simulation Smoother ---- *)

  fun drawStdNormals (k : int, gen : Random.gen) : RealVector.vector * Random.gen =
    let
      val arr = RealArray.array (k, 0.0)
      fun loop (i, g) =
        if i >= k then g
        else
          let
            val (u1Raw, g1) = Random.real g
            val (u2, g2) = Random.real g1
            val u1 = if u1Raw < 1.0e~300 then 1.0e~300 else u1Raw
            val rad = Math.sqrt (~2.0 * Math.ln u1)
            val ang = 2.0 * Math.pi * u2
            val z0 = rad * Math.cos ang
            val () = RealArray.update (arr, i, z0)
          in
            if i + 1 < k then
              (RealArray.update (arr, i + 1, rad * Math.sin ang);
               loop (i + 2, g2))
            else g2
          end
      val gOut = loop (0, gen)
    in
      (RealArray.vector arr, gOut)
    end

  fun simulationSmooth (spec : ssm_spec) (y : Tensor.f64) (nDraws : int, gen : Random.gen)
      : {states : Tensor.f64, eta : Tensor.f64, eps : Tensor.f64} * Random.gen =
    translateBoundary (fn () =>
      let
        val () =
          if nDraws < 0 then StatsError.fail (StatsError.InvalidInput, "nDraws must be >= 0")
          else if nDraws > #maxDraws lim then StatsError.fail (StatsError.LimitExceeded, "nDraws exceeds maxDraws")
          else ()
        val ssm = validateSsm (spec, y)
        val n = #n ssm
        val m = #m ssm
        val p = #p ssm
        val r = #r ssm
      in
        if nDraws = 0 then
          ({states = Tensor.zeros TensorDtype.f64 [0, n, m],
            eta = Tensor.zeros TensorDtype.f64 [0, n, r],
            eps = Tensor.zeros TensorDtype.f64 [0, n, p]}, gen)
        else
          let
            val base = runSmootherInternal ssm
            val baseStates = Tensor.toRealVector (#smoothedStates base)
            val baseEta = Tensor.toRealVector (#smoothedEta base)
            val baseEps = Tensor.toRealVector (#smoothedEps base)

            val p1Sqrt =
              if #diffuse ssm then vecZeros (m * m)
              else psdSqrtFactor (#P1 ssm, m)

            fun tvSqrt (tv : RealVector.vector tv_arr, dim : int) : RealVector.vector tv_arr =
              case tv of
                TvConst mat => TvConst (psdSqrtFactor (mat, dim))
              | TvVec vec => TvVec (Vector.map (fn mat => psdSqrtFactor (mat, dim)) vec)

            val qSqrts = tvSqrt (#Q ssm, r)
            val hSqrts = tvSqrt (#H ssm, p)

            val outStates = RealArray.array (nDraws * n * m, 0.0)
            val outEta = RealArray.array (nDraws * n * r, 0.0)
            val outEps = RealArray.array (nDraws * n * p, 0.0)

            fun oneDraw (dIdx : int, g : Random.gen) : Random.gen =
              if dIdx >= nDraws then g
              else
                let
                  val (z0, g1) = drawStdNormals (m, g)
                  val alpha0 =
                    if #diffuse ssm then #a1 ssm
                    else matAdd (#a1 ssm, matVec (p1Sqrt, m, m, z0))

                  val aPlusArr = RealArray.array (n * m, 0.0)
                  val etaPlusArr = RealArray.array (n * r, 0.0)
                  val epsPlusArr = RealArray.array (n * p, 0.0)
                  val yPlusArr = RealArray.array (n * p, 0.0)

                  fun simTime (t : int, alphaCur : RealVector.vector, gCur : Random.gen) : Random.gen =
                    if t >= n then gCur
                    else
                      let
                        val (zEps, gA) = drawStdNormals (p, gCur)
                        val (zEta, gB) = drawStdNormals (r, gA)
                        val hSqrt = getAt (hSqrts, t)
                        val qSqrt = getAt (qSqrts, t)
                        val epsT = matVec (hSqrt, p, p, zEps)
                        val etaT = if r = 0 then vecZeros 0 else matVec (qSqrt, r, r, zEta)

                        val Zt = getAt (#Z ssm, t)
                        val dt = getAt (#d ssm, t)
                        val yObsT = matAdd (matVec (Zt, p, m, alphaCur), matAdd (dt, epsT))

                        val () =
                          let
                            fun putAlpha i =
                              if i >= m then ()
                              else (RealArray.update (aPlusArr, t * m + i, RealVector.sub (alphaCur, i));
                                    putAlpha (i + 1))
                            fun putEta i =
                              if i >= r then ()
                              else (RealArray.update (etaPlusArr, t * r + i, RealVector.sub (etaT, i));
                                    putEta (i + 1))
                            fun putObs i =
                              if i >= p then ()
                              else
                                let
                                  val yOrig = RealVector.sub (#y ssm, t * p + i)
                                  val yVal = if Real.isNan yOrig then nan else RealVector.sub (yObsT, i)
                                in
                                  RealArray.update (epsPlusArr, t * p + i, RealVector.sub (epsT, i));
                                  RealArray.update (yPlusArr, t * p + i, yVal);
                                  putObs (i + 1)
                                end
                          in
                            putAlpha 0; putEta 0; putObs 0
                          end

                        val Tt = getAt (#T ssm, t)
                        val Rt = getAt (#R ssm, t)
                        val ct = getAt (#c ssm, t)
                        val rEta = if r = 0 then vecZeros m else matVec (Rt, m, r, etaT)
                        val alphaNext = matAdd (matVec (Tt, m, m, alphaCur), matAdd (ct, rEta))
                      in
                        simTime (t + 1, alphaNext, gB)
                      end

                  val gOut = simTime (0, alpha0, g1)
                  val ssmPlus : validated_ssm = {
                    n = n, m = m, p = p, r = r,
                    Z = #Z ssm, T = #T ssm, R = #R ssm, Q = #Q ssm, H = #H ssm,
                    d = #d ssm, c = #c ssm,
                    a1 = #a1 ssm, P1 = #P1 ssm, diffuse = #diffuse ssm,
                    y = RealArray.vector yPlusArr,
                    obsIndices = #obsIndices ssm
                  }
                  val simSmooth = runSmootherInternal ssmPlus
                  val hatAPlus = Tensor.toRealVector (#smoothedStates simSmooth)
                  val hatEtaPlus = Tensor.toRealVector (#smoothedEta simSmooth)
                  val hatEpsPlus = Tensor.toRealVector (#smoothedEps simSmooth)

                  val stOff = dIdx * n * m
                  val etaOff = dIdx * n * r
                  val epsOff = dIdx * n * p

                  fun fillDiff (dst : RealArray.array, off : int, baseV : RealVector.vector,
                                plusArr : RealArray.array, hatPlusV : RealVector.vector, len : int) =
                    let
                      fun loop i =
                        if i >= len then ()
                        else
                          let
                            val v = RealVector.sub (baseV, i) + RealArray.sub (plusArr, i) - RealVector.sub (hatPlusV, i)
                          in
                            RealArray.update (dst, off + i, v);
                            loop (i + 1)
                          end
                    in
                      loop 0
                    end

                  val () = fillDiff (outStates, stOff, baseStates, aPlusArr, hatAPlus, n * m)
                  val () = fillDiff (outEta, etaOff, baseEta, etaPlusArr, hatEtaPlus, n * r)
                  val () = fillDiff (outEps, epsOff, baseEps, epsPlusArr, hatEpsPlus, n * p)
                in
                  oneDraw (dIdx + 1, gOut)
                end

            val gFinal = oneDraw (0, gen)
          in
            ({states = Tensor.fromRealVector ([nDraws, n, m], RealArray.vector outStates),
              eta = Tensor.fromRealVector ([nDraws, n, r], RealArray.vector outEta),
              eps = Tensor.fromRealVector ([nDraws, n, p], RealArray.vector outEps)},
             gFinal)
          end
      end)

  (* ---- Structural Time Series ---- *)

  fun buildStructuralSsm (kind : structural_kind, vars : real list) : ssm_spec =
    case (kind, vars) of
      (LocalLevel, [obsV, lvlV]) =>
        {
          Z = TimeInvariant (Tensor.fromList TensorDtype.f64 ([1, 1], [1.0])),
          T = TimeInvariant (Tensor.fromList TensorDtype.f64 ([1, 1], [1.0])),
          R = TimeInvariant (Tensor.fromList TensorDtype.f64 ([1, 1], [1.0])),
          Q = TimeInvariant (Tensor.fromList TensorDtype.f64 ([1, 1], [lvlV])),
          H = TimeInvariant (Tensor.fromList TensorDtype.f64 ([1, 1], [obsV])),
          d = NONE,
          c = NONE,
          a1 = Tensor.zeros TensorDtype.f64 [1],
          P1 = Tensor.eye TensorDtype.f64 {rows = 1, cols = 1, k = 0},
          diffuse = true
        }
    | (LocalLinearTrend, [obsV, lvlV, slpV]) =>
        {
          Z = TimeInvariant (Tensor.fromList TensorDtype.f64 ([1, 2], [1.0, 0.0])),
          T = TimeInvariant (Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 1.0, 0.0, 1.0])),
          R = TimeInvariant (Tensor.eye TensorDtype.f64 {rows = 2, cols = 2, k = 0}),
          Q = TimeInvariant (Tensor.fromList TensorDtype.f64 ([2, 2], [lvlV, 0.0, 0.0, slpV])),
          H = TimeInvariant (Tensor.fromList TensorDtype.f64 ([1, 1], [obsV])),
          d = NONE,
          c = NONE,
          a1 = Tensor.zeros TensorDtype.f64 [2],
          P1 = Tensor.eye TensorDtype.f64 {rows = 2, cols = 2, k = 0},
          diffuse = true
        }
    | (BstsSeasonal s, [obsV, lvlV, slpV, seaV]) =>
        let
          val m = 2 + (s - 1)
          val zList = List.tabulate (m, fn j => if j = 0 orelse j = 2 then 1.0 else 0.0)
          val tList =
            List.tabulate (m * m, fn idx =>
              let val i = idx div m val j = idx mod m
              in
                if i = 0 then (if j = 0 orelse j = 1 then 1.0 else 0.0)
                else if i = 1 then (if j = 1 then 1.0 else 0.0)
                else if i = 2 then (if j >= 2 then ~1.0 else 0.0)
                else (if j = i - 1 then 1.0 else 0.0)
              end)
          val rList =
            List.tabulate (m * 3, fn idx =>
              let val i = idx div 3 val j = idx mod 3
              in
                if (i = 0 andalso j = 0) orelse (i = 1 andalso j = 1) orelse (i = 2 andalso j = 2)
                then 1.0 else 0.0
              end)
          val qList = [lvlV, 0.0, 0.0, 0.0, slpV, 0.0, 0.0, 0.0, seaV]
        in
          {
            Z = TimeInvariant (Tensor.fromList TensorDtype.f64 ([1, m], zList)),
            T = TimeInvariant (Tensor.fromList TensorDtype.f64 ([m, m], tList)),
            R = TimeInvariant (Tensor.fromList TensorDtype.f64 ([m, 3], rList)),
            Q = TimeInvariant (Tensor.fromList TensorDtype.f64 ([3, 3], qList)),
            H = TimeInvariant (Tensor.fromList TensorDtype.f64 ([1, 1], [obsV])),
            d = NONE,
            c = NONE,
            a1 = Tensor.zeros TensorDtype.f64 [m],
            P1 = Tensor.eye TensorDtype.f64 {rows = m, cols = m, k = 0},
            diffuse = true
          }
        end
    | _ => StatsError.fail (StatsError.InvalidConfig, "invalid structural parameter count")

  fun fitStructural (kind : structural_kind) (y : Tensor.f64) : structural_fit =
    translateBoundary (fn () =>
      let
        val (n, yVec) =
          case Tensor.shape y of
            [nn] => (nn, Tensor.toRealVector y)
          | [nn, 1] => (nn, Tensor.toRealVector y)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "fitStructural expects rank-1 [n] or [n, 1] tensor")
        val () =
          if n = 0 then StatsError.fail (StatsError.EmptyData, "input series y is empty")
          else if n > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "series length exceeds maxSamples")
          else ()
        val () =
          case kind of
            BstsSeasonal s =>
              if s < 2 then StatsError.fail (StatsError.InvalidConfig, "BstsSeasonal period must be >= 2")
              else if s > #maxOrder lim then StatsError.fail (StatsError.LimitExceeded, "seasonal period exceeds maxOrder")
              else ()
          | _ => ()

        val obsVals =
          let
            fun collect (i, acc) =
              if i < 0 then acc
              else
                let val v = RealVector.sub (yVec, i)
                in
                  if isInfReal v then StatsError.fail (StatsError.NonFiniteInput, "y contains +/-Inf")
                  else if Real.isNan v then collect (i - 1, acc)
                  else collect (i - 1, v :: acc)
                end
          in
            collect (n - 1, [])
          end
        val nObs = List.length obsVals
        val minObs =
          case kind of
            LocalLevel => 2
          | LocalLinearTrend => 3
          | BstsSeasonal s => s + 2
        val () =
          if nObs < minObs then
            StatsError.fail (StatsError.InsufficientData, "too few non-missing observations for structural model")
          else ()

        val meanObs =
          List.foldl (op +) 0.0 obsVals / Real.fromInt nObs
        val varObs =
          List.foldl (fn (v, acc) => acc + (v - meanObs) * (v - meanObs)) 0.0 obsVals / Real.fromInt (nObs - 1)
        val scale = if varObs > 1.0e~24 then Math.sqrt varObs else 1.0
        val yScaledVec = RealVector.map (fn v => if Real.isNan v then nan else (v - meanObs) / scale) yVec
        val yScaled = Tensor.fromRealVector ([n, 1], yScaledVec)
        val yMat = Tensor.fromRealVector ([n, 1], yVec)

        val kParams =
          case kind of
            LocalLevel => 2
          | LocalLinearTrend => 3
          | BstsSeasonal _ => 4

        fun evalNegLl (theta : RealVector.vector) : real =
          let
            val vars = List.tabulate (kParams, fn i => Math.exp (RealVector.sub (theta, i)))
            val sp = buildStructuralSsm (kind, vars)
            val ssm = validateSsm (sp, yScaled)
            val (kf, _) = runFilterInternal ssm
          in
            ~(#logLik kf)
          end

        fun evalGrad (thetaT : Tensor.f64) : Tensor.f64 =
          let
            val tv = Tensor.toRealVector thetaT
            val h = 1.0e~5
            val g = RealVector.tabulate (kParams, fn i =>
              let
                val tp = RealVector.tabulate (kParams, fn j => if j = i then RealVector.sub (tv, j) + h else RealVector.sub (tv, j))
                val tm = RealVector.tabulate (kParams, fn j => if j = i then RealVector.sub (tv, j) - h else RealVector.sub (tv, j))
              in
                (evalNegLl tp - evalNegLl tm) / (2.0 * h)
              end)
          in
            Tensor.fromRealVector ([kParams], g)
          end

        val loVec = Vector.tabulate (kParams, fn _ => SOME ~28.0)
        val hiVec = Vector.tabulate (kParams, fn _ => SOME 12.0)

        val starts =
          case kind of
            LocalLevel => [
              [Math.ln 0.5, Math.ln 0.1],
              [Math.ln 0.2, Math.ln 0.5]
            ]
          | LocalLinearTrend => [
              [Math.ln 0.5, Math.ln 0.1, Math.ln 0.01],
              [Math.ln 0.2, Math.ln 0.3, Math.ln 0.05]
            ]
          | BstsSeasonal _ => [
              [Math.ln 0.4, Math.ln 0.1, Math.ln 0.01, Math.ln 0.1],
              [Math.ln 0.2, Math.ln 0.2, Math.ln 0.02, Math.ln 0.05]
            ]

        fun runStart (sList : real list) =
          let
            val init = Tensor.fromList TensorDtype.f64 ([kParams], sList)
          in
            (TensorOptimize.lbfgsB {
              objective = fn t => evalNegLl (Tensor.toRealVector t),
              grad = evalGrad,
              initial = init,
              lower = loVec,
              upper = hiVec,
              historySize = 8,
              gradTol = 1.0e~6,
              stepTol = 1.0e~10,
              maxIter = 100
            })
            handle MathError.Error _ =>
              {params = init, objective = evalNegLl (Tensor.toRealVector init), iterations = 0, converged = false}
                 | TensorError.TensorError _ =>
              {params = init, objective = evalNegLl (Tensor.toRealVector init), iterations = 0, converged = false}
                 | StatsError.Error _ =>
              {params = init, objective = evalNegLl (Tensor.toRealVector init), iterations = 0, converged = false}
          end

        val results = List.map runStart starts
        val best =
          List.foldl (fn (r1, rBest) =>
            if #objective r1 < #objective rBest then r1 else rBest)
            (hd results) (tl results)

        val scale2 = scale * scale
        val bestVars =
          List.tabulate (kParams, fn i =>
            Math.exp (RealVector.sub (Tensor.toRealVector (#params best), i)) * scale2)
        val finalSpec = buildStructuralSsm (kind, bestVars)
        val sm = rtsSmooth finalSpec yMat
        val kf = #filtered sm

        val smSt = Tensor.toRealVector (#smoothedStates sm)
        val mDim =
          case kind of
            LocalLevel => 1
          | LocalLinearTrend => 2
          | BstsSeasonal s => s + 1
        val levelVec = RealVector.tabulate (n, fn t => RealVector.sub (smSt, t * mDim))
        val slopeOpt =
          case kind of
            LocalLevel => NONE
          | _ => SOME (Tensor.fromRealVector ([n], RealVector.tabulate (n, fn t => RealVector.sub (smSt, t * mDim + 1))))
        val seasonalOpt =
          case kind of
            BstsSeasonal _ => SOME (Tensor.fromRealVector ([n], RealVector.tabulate (n, fn t => RealVector.sub (smSt, t * mDim + 2))))
          | _ => NONE

        val innovs = Tensor.toRealVector (#innovations kf)
        val innovCovs = Tensor.toRealVector (#innovationCov kf)
        val mask = Tensor.toVector (#obsMask kf)
        val diffN = #diffuseSteps kf
        val resVec = RealVector.tabulate (n, fn t =>
          if t < diffN orelse not (Vector.sub (mask, t)) then 0.0
          else
            let val f = RealVector.sub (innovCovs, t)
            in if f > 0.0 then RealVector.sub (innovs, t) / Math.sqrt f else 0.0 end)

        val ll = #logLik kf
        val nEff = Int.max (1, nObs - diffN)
        val aic = 2.0 * Real.fromInt kParams - 2.0 * ll
        val bic = Math.ln (Real.fromInt nEff) * Real.fromInt kParams - 2.0 * ll
        val (obsV, lvlV, slpV, seaV) =
          case bestVars of
            [v0, v1] => (v0, v1, NONE, NONE)
          | [v0, v1, v2] => (v0, v1, SOME v2, NONE)
          | [v0, v1, v2, v3] => (v0, v1, SOME v2, SOME v3)
          | _ => (0.0, 0.0, NONE, NONE)
      in
        {
          kind = kind,
          spec = finalSpec,
          filter = kf,
          smooth = sm,
          obsVar = obsV,
          levelVar = lvlV,
          slopeVar = slpV,
          seasonalVar = seaV,
          level = Tensor.fromRealVector ([n], levelVec),
          slope = slopeOpt,
          seasonal = seasonalOpt,
          residuals = Tensor.fromRealVector ([n], resVec),
          logLik = ll,
          aic = aic,
          bic = bic,
          converged = #converged best
        }
      end)

  fun forecastStructural (fit : structural_fit) (horizon : int)
      : {mean : Tensor.f64, variance : Tensor.f64, lower95 : Tensor.f64, upper95 : Tensor.f64} =
    translateBoundary (fn () =>
      let
        val () =
          if horizon < 0 then StatsError.fail (StatsError.InvalidInput, "horizon must be >= 0")
          else if horizon > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "horizon exceeds maxSamples")
          else ()
      in
        if horizon = 0 then
          {mean = Tensor.zeros TensorDtype.f64 [0],
           variance = Tensor.zeros TensorDtype.f64 [0],
           lower95 = Tensor.zeros TensorDtype.f64 [0],
           upper95 = Tensor.zeros TensorDtype.f64 [0]}
        else
          let
            val sp = #spec fit
            fun getInv (TimeInvariant t) = Tensor.toRealVector t
              | getInv (TimeVarying v) = Tensor.toRealVector (Vector.sub (v, Vector.length v - 1))
            val Z = getInv (#Z sp)
            val T = getInv (#T sp)
            val R = getInv (#R sp)
            val Q = getInv (#Q sp)
            val H = getInv (#H sp)
            val m = Tensor.dim (#a1 sp, 0)
            val r = Tensor.dim (case #Q sp of TimeInvariant q => q | TimeVarying v => Vector.sub (v, 0), 0)
            val rq = matMulABt (matMul (R, m, r, Q, r), m, r, R, m)
            val h0 = RealVector.sub (H, 0)

            val meanArr = RealArray.array (horizon, 0.0)
            val varArr = RealArray.array (horizon, 0.0)
            val loArr = RealArray.array (horizon, 0.0)
            val hiArr = RealArray.array (horizon, 0.0)

            fun step (h : int, a : RealVector.vector, pMat : RealVector.vector) =
              if h >= horizon then ()
              else
                let
                  val mu = vecDot (Z, a)
                  val zp = matVec (pMat, m, m, Z)
                  val v = Real.max (0.0, vecDot (Z, zp) + h0)
                  val sd = Math.sqrt v
                  val () = RealArray.update (meanArr, h, mu)
                  val () = RealArray.update (varArr, h, v)
                  val () = RealArray.update (loArr, h, mu - z975 * sd)
                  val () = RealArray.update (hiArr, h, mu + z975 * sd)
                  val aNext = matVec (T, m, m, a)
                  val pNext = symmetrize (matAdd (matMulABt (matMul (T, m, m, pMat, m), m, m, T, m), rq), m)
                in
                  step (h + 1, aNext, pNext)
                end

            val a0 = Tensor.toRealVector (#forecastState (#filter fit))
            val p0 = Tensor.toRealVector (#forecastCov (#filter fit))
            val () = step (0, a0, p0)
          in
            {
              mean = Tensor.fromRealVector ([horizon], RealArray.vector meanArr),
              variance = Tensor.fromRealVector ([horizon], RealArray.vector varArr),
              lower95 = Tensor.fromRealVector ([horizon], RealArray.vector loArr),
              upper95 = Tensor.fromRealVector ([horizon], RealArray.vector hiArr)
            }
          end
      end)

  (* ---- Hamilton (1989) Filter + Kim (1994) Smoother Markov-Switching ---- *)

  fun defaultMarkovSpec (k : int) : markov_switching_spec =
    translateBoundary (fn () =>
      if k < 1 then StatsError.fail (StatsError.InvalidConfig, "kRegimes must be >= 1")
      else if k > #maxOrder lim then StatsError.fail (StatsError.LimitExceeded, "kRegimes exceeds maxOrder")
      else
        {
          kRegimes = k,
          arOrder = 0,
          switchingVariance = true,
          switchingAr = false,
          maxIter = 200,
          tol = 1.0e~8
        })

  fun ergodicDist (pMat : RealVector.vector, k : int) : RealVector.vector =
    if k = 1 then RealVector.fromList [1.0]
    else
      let
        (* Solve (I - P^T + 1 1^T) pi = 1 *)
        val aVec = RealVector.tabulate (k * k, fn idx =>
          let val i = idx div k val j = idx mod k
          in (if i = j then 1.0 else 0.0) - RealVector.sub (pMat, j * k + i) + 1.0 end)
        val bVec = RealVector.tabulate (k, fn _ => 1.0)
        val solved =
          SOME (Lapack.solve (Tensor.fromRealVector ([k, k], aVec), Tensor.fromRealVector ([k, 1], bVec)))
          handle TensorError.TensorError _ => NONE
        fun normalize v =
          let
            val clipped = RealVector.map (fn x => if x > 0.0 then x else 0.0) v
            val s = RealVector.foldl (op +) 0.0 clipped
          in
            if s > 0.0 andalso Real.isFinite s then RealVector.map (fn x => x / s) clipped
            else RealVector.tabulate (k, fn _ => 1.0 / Real.fromInt k)
          end
      in
        case solved of
          SOME t => normalize (Tensor.toRealVector t)
        | NONE =>
            let
              fun power (iter, v) =
                if iter >= 200 then normalize v
                else power (iter + 1, matTVec (pMat, k, k, v))
            in
              power (0, RealVector.tabulate (k, fn _ => 1.0 / Real.fromInt k))
            end
      end

  fun hamiltonKimPass (y : RealVector.vector, n : int, k : int, arOrd : int,
                       means : RealVector.vector, ar : RealVector.vector,
                       vars : RealVector.vector, transP : RealVector.vector) =
    let
      val tEff = n - arOrd
      val pi0 = ergodicDist (transP, k)
      val predArr = RealArray.array (tEff * k, 0.0)
      val filtArr = RealArray.array (tEff * k, 0.0)
      val smArr = RealArray.array (tEff * k, 0.0)
      val jointArr = RealArray.array ((Int.max (0, tEff - 1)) * k * k, 0.0)

      fun filterLoop (tIdx : int, xiPrev : RealVector.vector, llAcc : real) : real =
        if tIdx >= tEff then llAcc
        else
          let
            val tObs = arOrd + tIdx
            val yObs = RealVector.sub (y, tObs)
            val xiPred =
              if tIdx = 0 then pi0
              else matTVec (transP, k, k, xiPrev)

            val logJoint = RealVector.tabulate (k, fn s =>
              let
                val xp = RealVector.sub (xiPred, s)
              in
                if xp <= 0.0 then Real.negInf
                else
                  let
                    val arBase = s * arOrd
                    fun sumAr (l, acc) =
                      if l >= arOrd then acc
                      else sumAr (l + 1, acc + RealVector.sub (ar, arBase + l) * RealVector.sub (y, tObs - 1 - l))
                    val mu = RealVector.sub (means, s) + sumAr (0, 0.0)
                    val err = yObs - mu
                    val v = RealVector.sub (vars, s)
                  in
                    Math.ln xp - 0.5 * (lnTwoPi + Math.ln v + err * err / v)
                  end
              end)

            val maxLj =
              let
                fun findMax (s, m) =
                  if s >= k then m
                  else
                    let val v = RealVector.sub (logJoint, s)
                    in findMax (s + 1, if v > m then v else m) end
              in
                findMax (1, RealVector.sub (logJoint, 0))
              end

            val (llInc, xiFilt) =
              if not (Real.isFinite maxLj) then
                (Math.ln 1.0e~300, RealVector.tabulate (k, fn _ => 1.0 / Real.fromInt k))
              else
                let
                  val unnorm = RealVector.tabulate (k, fn s =>
                    let val lj = RealVector.sub (logJoint, s)
                    in if Real.isFinite lj then Math.exp (lj - maxLj) else 0.0 end)
                  val sumU = RealVector.foldl (op +) 0.0 unnorm
                  val normV = RealVector.map (fn x => x / sumU) unnorm
                in
                  (maxLj + Math.ln sumU, normV)
                end

            val () =
              let
                fun store s =
                  if s >= k then ()
                  else
                    (RealArray.update (predArr, tIdx * k + s, RealVector.sub (xiPred, s));
                     RealArray.update (filtArr, tIdx * k + s, RealVector.sub (xiFilt, s));
                     store (s + 1))
              in
                store 0
              end
          in
            filterLoop (tIdx + 1, xiFilt, llAcc + llInc)
          end

      val logLik = filterLoop (0, pi0, 0.0)

      (* Kim (1994) backward smoother *)
      val () =
        let
          val lastOff = (tEff - 1) * k
          fun copyLast s =
            if s >= k then ()
            else (RealArray.update (smArr, lastOff + s, RealArray.sub (filtArr, lastOff + s));
                  copyLast (s + 1))
        in
          copyLast 0
        end

      fun kimLoop (tIdx : int) =
        if tIdx < 0 then ()
        else
          let
            val off = tIdx * k
            val nextOff = (tIdx + 1) * k
            val jOff = tIdx * k * k
            val tmpJoint = RealArray.array (k * k, 0.0)
            fun fillI (i, tot) =
              if i >= k then tot
              else
                let
                  val fI = RealArray.sub (filtArr, off + i)
                  fun fillJ (j, acc) =
                    if j >= k then acc
                    else
                      let
                        val pIJ = RealVector.sub (transP, i * k + j)
                        val predJ = RealArray.sub (predArr, nextOff + j)
                        val smNextJ = RealArray.sub (smArr, nextOff + j)
                        val ratio = if predJ > 1.0e~300 then smNextJ / predJ else 0.0
                        val valIJ = fI * pIJ * ratio
                      in
                        RealArray.update (tmpJoint, i * k + j, valIJ);
                        fillJ (j + 1, acc + valIJ)
                      end
                in
                  fillI (i + 1, fillJ (0, tot))
                end
            val totSum = fillI (0, 0.0)
            val () =
              if totSum > 0.0 then
                let
                  val scale = 1.0 / totSum
                  fun writeRow i =
                    if i >= k then ()
                    else
                      let
                        fun sumCols (j, sAcc) =
                          if j >= k then sAcc
                          else
                            let val v = RealArray.sub (tmpJoint, i * k + j) * scale
                            in
                              RealArray.update (jointArr, jOff + i * k + j, v);
                              sumCols (j + 1, sAcc + v)
                            end
                        val smI = sumCols (0, 0.0)
                      in
                        RealArray.update (smArr, off + i, smI);
                        writeRow (i + 1)
                      end
                in
                  writeRow 0
                end
              else
                let
                  fun fallbackRow i =
                    if i >= k then ()
                    else
                      let
                        val fI = RealArray.sub (filtArr, off + i)
                        fun fillJ j =
                          if j >= k then ()
                          else (RealArray.update (jointArr, jOff + i * k + j, fI * RealVector.sub (transP, i * k + j));
                                fillJ (j + 1))
                      in
                        fillJ 0;
                        RealArray.update (smArr, off + i, fI);
                        fallbackRow (i + 1)
                      end
                in
                  fallbackRow 0
                end
          in
            kimLoop (tIdx - 1)
          end

      val () = kimLoop (tEff - 2)
    in
      {
        logLik = logLik,
        stationary = pi0,
        pred = RealArray.vector predArr,
        filt = RealArray.vector filtArr,
        smooth = RealArray.vector smArr,
        joint = RealArray.vector jointArr
      }
    end

  fun fitMarkovSwitching (spec : markov_switching_spec) (yTensor : Tensor.f64) : markov_switching_fit =
    translateBoundary (fn () =>
      let
        val k = #kRegimes spec
        val p = #arOrder spec
        val maxIt = #maxIter spec
        val tol = #tol spec
        val () =
          if k < 1 then StatsError.fail (StatsError.InvalidConfig, "kRegimes must be >= 1")
          else if k > #maxOrder lim then StatsError.fail (StatsError.LimitExceeded, "kRegimes exceeds maxOrder")
          else if p < 0 then StatsError.fail (StatsError.InvalidConfig, "arOrder must be >= 0")
          else if p > #maxOrder lim then StatsError.fail (StatsError.LimitExceeded, "arOrder exceeds maxOrder")
          else if maxIt < 1 then StatsError.fail (StatsError.InvalidConfig, "maxIter must be >= 1")
          else if maxIt > #maxIter lim then StatsError.fail (StatsError.LimitExceeded, "maxIter exceeds maxIter limit")
          else if not (Real.isFinite tol) orelse tol <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "tol must be finite and > 0")
          else ()

        val (n, yVec) =
          case Tensor.shape yTensor of
            [nn] => (nn, checkFiniteTensor ("y", yTensor))
          | [nn, 1] => (nn, checkFiniteTensor ("y", yTensor))
          | _ => StatsError.fail (StatsError.ShapeMismatch, "fitMarkovSwitching expects rank-1 [n] or [n, 1] tensor")
        val () =
          if n = 0 then StatsError.fail (StatsError.EmptyData, "y is empty")
          else if n > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "y length exceeds maxSamples")
          else ()
        val tEff = n - p
        val () =
          if tEff < k + 1 orelse tEff <= p then
            StatsError.fail (StatsError.InsufficientData, "insufficient observations for Markov-switching model")
          else ()

        val ySub = RealVector.tabulate (tEff, fn t => RealVector.sub (yVec, p + t))
        val yMean = RealVector.foldl (op +) 0.0 ySub / Real.fromInt tEff
        val yVarRaw =
          RealVector.foldl (fn (v, acc) => acc + (v - yMean) * (v - yMean)) 0.0 ySub / Real.fromInt tEff
        val yVar = if yVarRaw > 1.0e~18 then yVarRaw else 1.0e~6
        val minVar = 1.0e~9 * yVar
        (* Center series around yMean for scale-invariant normal equations and L-BFGS-B conditioning;
           intercepts are mapped back to the original scale via c_s = c~_s + (1 - sum phi_{s,l}) * yMean. *)
        val yWork = RealVector.map (fn v => v - yMean) yVec
        val ySubWork = RealVector.tabulate (tEff, fn t => RealVector.sub (yWork, p + t))

        (* Weighted OLS helper for a single regime or pooled *)
        fun solveWls (nCols : int, xMat : RealVector.vector, wVec : RealVector.vector, yTgt : RealVector.vector)
            : RealVector.vector =
          let
            val xtwx = RealArray.array (nCols * nCols, 0.0)
            val xtwy = RealArray.array (nCols, 0.0)
            fun accum t =
              if t >= tEff then ()
              else
                let
                  val w = RealVector.sub (wVec, t)
                  val yt = RealVector.sub (yTgt, t)
                  val xOff = t * nCols
                  fun loopI i =
                    if i >= nCols then ()
                    else
                      let
                        val wxi = w * RealVector.sub (xMat, xOff + i)
                        val () = RealArray.update (xtwy, i, RealArray.sub (xtwy, i) + wxi * yt)
                        fun loopJ j =
                          if j >= nCols then ()
                          else
                            (RealArray.update (xtwx, i * nCols + j,
                               RealArray.sub (xtwx, i * nCols + j) + wxi * RealVector.sub (xMat, xOff + j));
                             loopJ (j + 1))
                      in
                        loopJ 0; loopI (i + 1)
                      end
                in
                  loopI 0; accum (t + 1)
                end
            val () = accum 0
            (* Per-diagonal relative ridge avoids distorting columns of different scales *)
            val xtwxVec = RealArray.vector xtwx
            val xtwyTen = Tensor.fromRealVector ([nCols, 1], RealArray.vector xtwy)
            fun solveWithRidge (relReg : real) =
              let
                val aVec = RealVector.tabulate (nCols * nCols, fn idx =>
                  let val v = RealVector.sub (xtwxVec, idx)
                  in if (idx div nCols) = (idx mod nCols) then v + relReg * Real.max (1.0, Real.abs v) else v end)
              in
                Lapack.solve (Tensor.fromRealVector ([nCols, nCols], aVec), xtwyTen)
              end
            val solT =
              (solveWithRidge 1.0e~12)
              handle TensorError.TensorError _ => solveWithRidge 1.0e~8
          in
            Tensor.toRealVector solT
          end

        (* Global design matrix [tEff, 1 + p] on centered series *)
        val xDesign =
          RealVector.tabulate (tEff * (1 + p), fn idx =>
            let val t = idx div (1 + p) val col = idx mod (1 + p)
            in if col = 0 then 1.0 else RealVector.sub (yWork, p + t - col) end)
        val unitW = RealVector.tabulate (tEff, fn _ => 1.0)
        val globalOls = solveWls (1 + p, xDesign, unitW, ySubWork)
        val globalAr = RealVector.tabulate (p, fn l => RealVector.sub (globalOls, 1 + l))

        (* AR-filtered intercept series u_t - sum_l globalAr_l u_{t-l} for quantile initialization *)
        val yInitTarget =
          if p = 0 then ySubWork
          else
            RealVector.tabulate (tEff, fn t =>
              let
                val tObs = p + t
                fun sumAr (l, acc) =
                  if l >= p then acc
                  else sumAr (l + 1, acc + RealVector.sub (globalAr, l) * RealVector.sub (yWork, tObs - 1 - l))
              in RealVector.sub (yWork, tObs) - sumAr (0, 0.0) end)
        val initTargetMean = RealVector.foldl (op +) 0.0 yInitTarget / Real.fromInt tEff
        val initTargetVarRaw =
          RealVector.foldl (fn (v, acc) => acc + (v - initTargetMean) * (v - initTargetMean)) 0.0 yInitTarget / Real.fromInt tEff
        val initTargetVar = if initTargetVarRaw > 1.0e~18 then initTargetVarRaw else yVar

        fun buildQuantileInit (target : RealVector.vector, arInit : RealVector.vector, fallbackVar : real) =
          let
            val sorted =
              Tensor.toRealVector (Tensor.sort {axis = 0, descending = false} (Tensor.fromRealVector ([tEff], target)))
            val mArr = RealArray.array (k, 0.0)
            val vArr = RealArray.array (k, 0.0)
            fun fillCluster rIdx =
              if rIdx >= k then ()
              else
                let
                  val sIdx = (rIdx * tEff) div k
                  val eIdx = Int.max (sIdx + 1, ((rIdx + 1) * tEff) div k)
                  val cnt = Real.fromInt (eIdx - sIdx)
                  fun sumLoop (i, s1) =
                    if i >= eIdx then s1 else sumLoop (i + 1, s1 + RealVector.sub (sorted, i))
                  val mu = sumLoop (sIdx, 0.0) / cnt
                  fun varLoop (i, s2) =
                    if i >= eIdx then s2
                    else
                      let val d = RealVector.sub (sorted, i) - mu
                      in varLoop (i + 1, s2 + d * d) end
                  val v = Real.max (minVar, varLoop (sIdx, 0.0) / cnt)
                in
                  RealArray.update (mArr, rIdx, mu);
                  RealArray.update (vArr, rIdx, v);
                  fillCluster (rIdx + 1)
                end
            val () = fillCluster 0
            val mVec = RealArray.vector mArr
            val vVec = RealArray.vector vArr
          in
            (mVec, arInit, if #switchingVariance spec then vVec else RealVector.tabulate (k, fn _ => fallbackVar))
          end

        val initMeanSplit =
          buildQuantileInit (yInitTarget, RealVector.tabulate (k * p, fn idx => RealVector.sub (globalAr, idx mod p)), initTargetVar)
        (* Level-quantile split with ar = 0 escapes Perron unit-root bias on persistent AR regime switches *)
        val initLevelSplit =
          buildQuantileInit (ySubWork, vecZeros (k * p), yVar)

        val sqDev = RealVector.map (fn v => (v - initTargetMean) * (v - initTargetMean)) yInitTarget
        val devOrder = Tensor.toVector (Tensor.argsort {axis = 0, descending = false} (Tensor.fromRealVector ([tEff], sqDev)))

        val initVarSplit =
          let
            val mArr = RealArray.array (k, 0.0)
            val vArr = RealArray.array (k, 0.0)
            val sdInit = Math.sqrt initTargetVar
            fun fillCluster rIdx =
              if rIdx >= k then ()
              else
                let
                  val sIdx = (rIdx * tEff) div k
                  val eIdx = Int.max (sIdx + 1, ((rIdx + 1) * tEff) div k)
                  val cnt = Real.fromInt (eIdx - sIdx)
                  fun sumLoop (i, s1) =
                    if i >= eIdx then s1
                    else
                      let val origIdx = Int64.toInt (Vector.sub (devOrder, i))
                      in sumLoop (i + 1, s1 + RealVector.sub (yInitTarget, origIdx)) end
                  val mu = sumLoop (sIdx, 0.0) / cnt + (Real.fromInt rIdx - 0.5 * Real.fromInt (k - 1)) * 1.0e~3 * sdInit
                  fun varLoop (i, s2) =
                    if i >= eIdx then s2
                    else
                      let
                        val origIdx = Int64.toInt (Vector.sub (devOrder, i))
                        val d = RealVector.sub (yInitTarget, origIdx) - mu
                      in varLoop (i + 1, s2 + d * d) end
                  val v = Real.max (minVar, varLoop (sIdx, 0.0) / cnt)
                in
                  RealArray.update (mArr, rIdx, mu);
                  RealArray.update (vArr, rIdx, v);
                  fillCluster (rIdx + 1)
                end
            val () = fillCluster 0
            val arVec = RealVector.tabulate (k * p, fn idx => RealVector.sub (globalAr, idx mod p))
          in
            (RealArray.vector mArr, arVec, RealArray.vector vArr)
          end

        val initP =
          if k = 1 then RealVector.fromList [1.0]
          else
            let val off = 0.1 / Real.fromInt (k - 1)
            in RealVector.tabulate (k * k, fn idx => if (idx div k) = (idx mod k) then 0.9 else off) end

        fun runEm (m0 : RealVector.vector, ar0 : RealVector.vector, v0 : RealVector.vector) =
          let
            fun emLoop (iter : int, means : RealVector.vector, ar : RealVector.vector,
                        vars : RealVector.vector, transP : RealVector.vector, prevLl : real) =
              let
                val pass = hamiltonKimPass (yWork, n, k, p, means, ar, vars, transP)
                val curLl = #logLik pass
              in
                if iter > 0 andalso Real.abs (curLl - prevLl) <= tol * (1.0 + Real.abs curLl) then
                  (means, ar, vars, transP, pass, true, iter)
                else if iter >= maxIt then
                  (means, ar, vars, transP, pass, false, iter)
                else
                  let
                    val sm = #smooth pass
                    val jt = #joint pass

                    (* M-step: transition matrix *)
                    val newP =
                      if k = 1 then transP
                      else
                        let val pArr = RealArray.array (k * k, 0.0)
                        in
                          let
                            fun rowLoop i =
                              if i >= k then ()
                              else
                                let
                                  fun sumRow (j, acc) =
                                    if j >= k then acc
                                    else
                                      let
                                        fun sumT (t, tAcc) =
                                          if t >= tEff - 1 then tAcc
                                          else sumT (t + 1, tAcc + RealVector.sub (jt, t * k * k + i * k + j))
                                        val sIJ = Real.max (1.0e~12, sumT (0, 0.0))
                                      in
                                        RealArray.update (pArr, i * k + j, sIJ);
                                        sumRow (j + 1, acc + sIJ)
                                      end
                                  val rowSum = sumRow (0, 0.0)
                                  fun normRow j =
                                    if j >= k then ()
                                    else (RealArray.update (pArr, i * k + j, RealArray.sub (pArr, i * k + j) / rowSum);
                                          normRow (j + 1))
                                in
                                  normRow 0; rowLoop (i + 1)
                                end
                            val () = rowLoop 0
                          in
                            RealArray.vector pArr
                          end
                        end

                    (* M-step: regression coefficients (means and AR) *)
                    val (newMeans, newAr) =
                      if #switchingAr spec orelse p = 0 then
                        let
                          val mArr = RealArray.array (k, 0.0)
                          val arArr = RealArray.array (k * p, 0.0)
                          fun fitRegime s =
                            if s >= k then ()
                            else
                              let
                                val wS = RealVector.tabulate (tEff, fn t => RealVector.sub (sm, t * k + s))
                                val beta = solveWls (1 + p, xDesign, wS, ySubWork)
                                val () = RealArray.update (mArr, s, RealVector.sub (beta, 0))
                                fun copyAr l =
                                  if l >= p then ()
                                  else (RealArray.update (arArr, s * p + l, RealVector.sub (beta, 1 + l));
                                        copyAr (l + 1))
                              in
                                copyAr 0; fitRegime (s + 1)
                              end
                          val () = fitRegime 0
                        in
                          (RealArray.vector mArr, RealArray.vector arArr)
                        end
                      else
                        (* Pooled AR + switching regime means: design has k dummy cols + p AR cols *)
                        let
                          val nCols = k + p
                          val xtwx = RealArray.array (nCols * nCols, 0.0)
                          val xtwy = RealArray.array (nCols, 0.0)
                          fun accum t =
                            if t >= tEff then ()
                            else
                              let
                                val yt = RealVector.sub (ySubWork, t)
                                fun loopS s =
                                  if s >= k then ()
                                  else
                                    let
                                      val w = RealVector.sub (sm, t * k + s) / RealVector.sub (vars, s)
                                      (* row has 1.0 at col s, and u_{t-1..t-p} at cols k..k+p-1 *)
                                      val () = RealArray.update (xtwy, s, RealArray.sub (xtwy, s) + w * yt)
                                      val () = RealArray.update (xtwx, s * nCols + s, RealArray.sub (xtwx, s * nCols + s) + w)
                                      fun loopL l =
                                        if l >= p then ()
                                        else
                                          let
                                            val xl = RealVector.sub (yWork, p + t - 1 - l)
                                            val cl = k + l
                                          in
                                            RealArray.update (xtwx, s * nCols + cl, RealArray.sub (xtwx, s * nCols + cl) + w * xl);
                                            RealArray.update (xtwx, cl * nCols + s, RealArray.sub (xtwx, cl * nCols + s) + w * xl);
                                            RealArray.update (xtwy, cl, RealArray.sub (xtwy, cl) + w * xl * yt);
                                            let
                                              fun loopL2 l2 =
                                                if l2 >= p then ()
                                                else
                                                  let val xl2 = RealVector.sub (yWork, p + t - 1 - l2)
                                                  in
                                                    RealArray.update (xtwx, cl * nCols + (k + l2),
                                                      RealArray.sub (xtwx, cl * nCols + (k + l2)) + w * xl * xl2);
                                                    loopL2 (l2 + 1)
                                                  end
                                            in
                                              loopL2 0
                                            end;
                                            loopL (l + 1)
                                          end
                                    in
                                      loopL 0; loopS (s + 1)
                                    end
                              in
                                loopS 0; accum (t + 1)
                              end
                          val () = accum 0
                          val xtwxVec = RealArray.vector xtwx
                          val xtwyTen = Tensor.fromRealVector ([nCols, 1], RealArray.vector xtwy)
                          fun solvePooled (relReg : real) =
                            let
                              val aVec = RealVector.tabulate (nCols * nCols, fn idx =>
                                let val v = RealVector.sub (xtwxVec, idx)
                                in if (idx div nCols) = (idx mod nCols) then v + relReg * Real.max (1.0, Real.abs v) else v end)
                            in
                              Lapack.solve (Tensor.fromRealVector ([nCols, nCols], aVec), xtwyTen)
                            end
                          val beta = Tensor.toRealVector (
                            (solvePooled 1.0e~12)
                            handle TensorError.TensorError _ => solvePooled 1.0e~8)
                          val mVec = RealVector.tabulate (k, fn s => RealVector.sub (beta, s))
                          val arVec = RealVector.tabulate (k * p, fn idx => RealVector.sub (beta, k + (idx mod p)))
                        in
                          (mVec, arVec)
                        end

                    (* M-step: variances *)
                    val newVars =
                      if #switchingVariance spec then
                        RealVector.tabulate (k, fn s =>
                          let
                            val arBase = s * p
                            val muS = RealVector.sub (newMeans, s)
                            fun accum (t, num, den) =
                              if t >= tEff then (num, den)
                              else
                                let
                                  val w = RealVector.sub (sm, t * k + s)
                                  val tObs = p + t
                                  fun sumAr (l, acc) =
                                    if l >= p then acc
                                    else sumAr (l + 1, acc + RealVector.sub (newAr, arBase + l) * RealVector.sub (yWork, tObs - 1 - l))
                                  val e = RealVector.sub (yWork, tObs) - muS - sumAr (0, 0.0)
                                in
                                  accum (t + 1, num + w * e * e, den + w)
                                end
                            val (num, den) = accum (0, 0.0, 0.0)
                          in
                            Real.max (minVar, if den > 1.0e~12 then num / den else yVar)
                          end)
                      else
                        let
                          fun accumT (t, num, den) =
                            if t >= tEff then (num, den)
                            else
                              let
                                val tObs = p + t
                                fun accumS (s, nA, dA) =
                                  if s >= k then (nA, dA)
                                  else
                                    let
                                      val w = RealVector.sub (sm, t * k + s)
                                      val arBase = s * p
                                      val muS = RealVector.sub (newMeans, s)
                                      fun sumAr (l, acc) =
                                        if l >= p then acc
                                        else sumAr (l + 1, acc + RealVector.sub (newAr, arBase + l) * RealVector.sub (yWork, tObs - 1 - l))
                                      val e = RealVector.sub (yWork, tObs) - muS - sumAr (0, 0.0)
                                    in
                                      accumS (s + 1, nA + w * e * e, dA + w)
                                    end
                                val (n1, d1) = accumS (0, num, den)
                              in
                                accumT (t + 1, n1, d1)
                              end
                          val (num, den) = accumT (0, 0.0, 0.0)
                          val vPooled = Real.max (minVar, if den > 1.0e~12 then num / den else yVar)
                        in
                          RealVector.tabulate (k, fn _ => vPooled)
                        end
                  in
                    emLoop (iter + 1, newMeans, newAr, newVars, newP, curLl)
                  end
              end
          in
            emLoop (0, m0, ar0, v0, initP, Real.negInf)
          end

        val emA = runEm initMeanSplit
        val emLvl = if p > 0 then runEm initLevelSplit else emA
        val emBest1 = if #logLik (#5 emLvl) > #logLik (#5 emA) then emLvl else emA
        val emB = if #switchingVariance spec then runEm initVarSplit else emBest1
        val (emMeans, emAr, emVars, emP, emPass, emConv, emIters) =
          if #logLik (#5 emB) > #logLik (#5 emBest1) then emB else emBest1

        (* L-BFGS-B polish over exact Hamilton log-likelihood *)
        val nTransParams = k * (k - 1)
        val nVarParams = if #switchingVariance spec then k else 1
        val nArParams = if #switchingAr spec then k * p else p
        val totalTheta = k + nArParams + nVarParams + nTransParams

        fun packParams (means : RealVector.vector, ar : RealVector.vector,
                        vars : RealVector.vector, transP : RealVector.vector) : RealVector.vector =
          let
            val arr = RealArray.array (totalTheta, 0.0)
            val () =
              let
                fun putM i = if i >= k then () else (RealArray.update (arr, i, RealVector.sub (means, i)); putM (i + 1))
                fun putAr i = if i >= nArParams then () else (RealArray.update (arr, k + i, RealVector.sub (ar, i)); putAr (i + 1))
                fun putV i = if i >= nVarParams then () else (RealArray.update (arr, k + nArParams + i, Math.ln (RealVector.sub (vars, i))); putV (i + 1))
                fun putP (i, idx) =
                  if i >= k then ()
                  else
                    let
                      val pii = Real.max (1.0e~12, RealVector.sub (transP, i * k + i))
                      fun loopJ (j, curIdx) =
                        if j >= k then curIdx
                        else if j = i then loopJ (j + 1, curIdx)
                        else
                          let
                            val pij = Real.max (1.0e~12, RealVector.sub (transP, i * k + j))
                            val logit = Real.max (~15.0, Real.min (15.0, Math.ln (pij / pii)))
                          in
                            RealArray.update (arr, curIdx, logit);
                            loopJ (j + 1, curIdx + 1)
                          end
                      val nextIdx = loopJ (0, idx)
                    in
                      putP (i + 1, nextIdx)
                    end
              in
                putM 0; putAr 0; putV 0; putP (0, k + nArParams + nVarParams)
              end
          in
            RealArray.vector arr
          end

        fun unpackParams (theta : RealVector.vector) =
          let
            val means = RealVector.tabulate (k, fn i => RealVector.sub (theta, i))
            val ar =
              if p = 0 then vecZeros 0
              else if #switchingAr spec then
                RealVector.tabulate (k * p, fn i => RealVector.sub (theta, k + i))
              else
                RealVector.tabulate (k * p, fn i => RealVector.sub (theta, k + (i mod p)))
            val vars =
              if #switchingVariance spec then
                RealVector.tabulate (k, fn i => Math.exp (RealVector.sub (theta, k + nArParams + i)))
              else
                let val v = Math.exp (RealVector.sub (theta, k + nArParams))
                in RealVector.tabulate (k, fn _ => v) end
            val transP =
              if k = 1 then RealVector.fromList [1.0]
              else
                let
                  val pArr = RealArray.array (k * k, 0.0)
                  fun fillRow (i, idx) =
                    if i >= k then ()
                    else
                      let
                        val logits = RealArray.array (k, 0.0)
                        fun fillJ (j, curIdx, maxL) =
                          if j >= k then (curIdx, maxL)
                          else if j = i then
                            (RealArray.update (logits, j, 0.0); fillJ (j + 1, curIdx, Real.max (maxL, 0.0)))
                          else
                            let val v = RealVector.sub (theta, curIdx)
                            in RealArray.update (logits, j, v); fillJ (j + 1, curIdx + 1, Real.max (maxL, v)) end
                        val (nextIdx, maxL) = fillJ (0, idx, 0.0)
                        fun sumE (j, acc) =
                          if j >= k then acc
                          else
                            let val e = Math.exp (RealArray.sub (logits, j) - maxL)
                            in RealArray.update (logits, j, e); sumE (j + 1, acc + e) end
                        val sE = sumE (0, 0.0)
                        fun normJ j =
                          if j >= k then ()
                          else (RealArray.update (pArr, i * k + j, RealArray.sub (logits, j) / sE); normJ (j + 1))
                      in
                        normJ 0; fillRow (i + 1, nextIdx)
                      end
                  val () = fillRow (0, k + nArParams + nVarParams)
                in
                  RealArray.vector pArr
                end
          in
            (means, ar, vars, transP)
          end

        fun evalNegLlTheta (theta : RealVector.vector) : real =
          let
            val (ms, ars, vs, ps) = unpackParams theta
            val res = hamiltonKimPass (yWork, n, k, p, ms, ars, vs, ps)
          in
            ~(#logLik res)
          end

        fun evalGradTheta (thetaT : Tensor.f64) : Tensor.f64 =
          let
            val tv = Tensor.toRealVector thetaT
            val h = 1.0e~5
            val g = RealVector.tabulate (totalTheta, fn i =>
              let
                val tp = RealVector.tabulate (totalTheta, fn j => if j = i then RealVector.sub (tv, j) + h else RealVector.sub (tv, j))
                val tm = RealVector.tabulate (totalTheta, fn j => if j = i then RealVector.sub (tv, j) - h else RealVector.sub (tv, j))
              in
                (evalNegLlTheta tp - evalNegLlTheta tm) / (2.0 * h)
              end)
          in
            Tensor.fromRealVector ([totalTheta], g)
          end

        val sdY = Math.sqrt yVar
        val meanSpan = 50.0 * (sdY + 1.0)
        val loVec = RealVector.tabulate (totalTheta, fn i =>
          if i < k then RealVector.sub (emMeans, i) - meanSpan
          else if i < k + nArParams then
            Real.min (~5.0, RealVector.sub (emAr, i - k) - 2.0)
          else if i < k + nArParams + nVarParams then Math.ln minVar
          else ~18.0)
        val hiVec = RealVector.tabulate (totalTheta, fn i =>
          if i < k then RealVector.sub (emMeans, i) + meanSpan
          else if i < k + nArParams then
            Real.max (5.0, RealVector.sub (emAr, i - k) + 2.0)
          else if i < k + nArParams + nVarParams then
            Real.max (Math.ln (1.0e6 * yVar), Math.ln (RealVector.sub (emVars, i - k - nArParams)) + 2.0)
          else 18.0)

        val initTheta = packParams (emMeans, emAr, emVars, emP)
        val optRes =
          (TensorOptimize.lbfgsB {
            objective = fn t => evalNegLlTheta (Tensor.toRealVector t),
            grad = evalGradTheta,
            initial = Tensor.fromRealVector ([totalTheta], initTheta),
            lower = Vector.tabulate (totalTheta, fn i => SOME (RealVector.sub (loVec, i))),
            upper = Vector.tabulate (totalTheta, fn i => SOME (RealVector.sub (hiVec, i))),
            historySize = 10,
            gradTol = 1.0e~6,
            stepTol = 1.0e~10,
            maxIter = 120
          })
          handle MathError.Error _ =>
            {params = Tensor.fromRealVector ([totalTheta], initTheta),
             objective = ~(#logLik emPass), iterations = 0, converged = false}
               | TensorError.TensorError _ =>
            {params = Tensor.fromRealVector ([totalTheta], initTheta),
             objective = ~(#logLik emPass), iterations = 0, converged = false}

        val (rawMeansC, rawAr, rawVars, rawP, rawPass, rawConv) =
          if ~(#objective optRes) > #logLik emPass then
            let
              val (ms, ars, vs, ps) = unpackParams (Tensor.toRealVector (#params optRes))
              val pass = hamiltonKimPass (yWork, n, k, p, ms, ars, vs, ps)
            in
              (ms, ars, vs, ps, pass, emConv orelse #converged optRes)
            end
          else
            (emMeans, emAr, emVars, emP, emPass,
             emConv orelse (#converged optRes andalso ~(#objective optRes) >= #logLik emPass - 1.0e~10))

        (* Map centered regime intercepts back to original uncentered scale:
           c_s = c~_s + (1 - sum_l phi_{s,l}) * yMean *)
        val rawMeans = RealVector.tabulate (k, fn s =>
          let
            fun sumAr (l, acc) =
              if l >= p then acc
              else sumAr (l + 1, acc + RealVector.sub (rawAr, s * p + l))
          in
            RealVector.sub (rawMeansC, s) + (1.0 - sumAr (0, 0.0)) * yMean
          end)

        (* Canonically order regimes by ascending mean (tie-breaking by ascending variance) *)
        val perm =
          let
            val idxs = List.tabulate (k, fn i => i)
            fun less (i, j) =
              let
                val mi = RealVector.sub (rawMeans, i)
                val mj = RealVector.sub (rawMeans, j)
              in
                if Real.abs (mi - mj) > 1.0e~12 * (1.0 + Real.abs mi + Real.abs mj) then mi < mj
                else RealVector.sub (rawVars, i) < RealVector.sub (rawVars, j)
              end
            fun insert (x, []) = [x]
              | insert (x, y :: ys) = if less (x, y) then x :: y :: ys else y :: insert (x, ys)
            val sorted = List.foldl insert [] idxs
          in
            Vector.fromList sorted
          end

        val ordMeans = RealVector.tabulate (k, fn i => RealVector.sub (rawMeans, Vector.sub (perm, i)))
        val ordVars = RealVector.tabulate (k, fn i => RealVector.sub (rawVars, Vector.sub (perm, i)))
        val ordAr = RealVector.tabulate (k * p, fn idx =>
          let val i = idx div p val l = idx mod p
          in RealVector.sub (rawAr, Vector.sub (perm, i) * p + l) end)
        val ordP = RealVector.tabulate (k * k, fn idx =>
          let val i = idx div k val j = idx mod k
          in RealVector.sub (rawP, Vector.sub (perm, i) * k + Vector.sub (perm, j)) end)
        val ordStat = RealVector.tabulate (k, fn i => RealVector.sub (#stationary rawPass, Vector.sub (perm, i)))
        val ordFilt = RealVector.tabulate (tEff * k, fn idx =>
          let val t = idx div k val i = idx mod k
          in RealVector.sub (#filt rawPass, t * k + Vector.sub (perm, i)) end)
        val ordPred = RealVector.tabulate (tEff * k, fn idx =>
          let val t = idx div k val i = idx mod k
          in RealVector.sub (#pred rawPass, t * k + Vector.sub (perm, i)) end)
        val ordSmooth = RealVector.tabulate (tEff * k, fn idx =>
          let val t = idx div k val i = idx mod k
          in RealVector.sub (#smooth rawPass, t * k + Vector.sub (perm, i)) end)

        val ll = #logLik rawPass
        val aic = 2.0 * Real.fromInt totalTheta - 2.0 * ll
        val bic = Math.ln (Real.fromInt tEff) * Real.fromInt totalTheta - 2.0 * ll
      in
        {
          kRegimes = k,
          arOrder = p,
          regimeMeans = Tensor.fromRealVector ([k], ordMeans),
          regimeAr = Tensor.fromRealVector ([k, p], ordAr),
          regimeVariances = Tensor.fromRealVector ([k], ordVars),
          transitionMatrix = Tensor.fromRealVector ([k, k], ordP),
          stationaryProbs = Tensor.fromRealVector ([k], ordStat),
          filteredProbs = Tensor.fromRealVector ([tEff, k], ordFilt),
          predictedProbs = Tensor.fromRealVector ([tEff, k], ordPred),
          smoothedProbs = Tensor.fromRealVector ([tEff, k], ordSmooth),
          logLik = ll,
          aic = aic,
          bic = bic,
          converged = rawConv,
          iterations = emIters
        }
      end)

  (* ---- Square-Root Kalman (`G13E*`), EKF, UKF & Bootstrap Particle Filter ---- *)

  type sqrt_kalman_result = {
    filteredStates : Tensor.f64,
    filteredSqrtCov : Tensor.f64,
    filteredCov : Tensor.f64,
    predictedStates : Tensor.f64,
    predictedSqrtCov : Tensor.f64,
    predictedCov : Tensor.f64,
    innovations : Tensor.f64,
    innovationCov : Tensor.f64,
    logLik : real,
    logLikTerms : Tensor.f64
  }

  type nonlinear_filter_result = {
    filteredStates : Tensor.f64,
    filteredCov : Tensor.f64,
    predictedStates : Tensor.f64,
    predictedCov : Tensor.f64,
    innovations : Tensor.f64,
    innovationCov : Tensor.f64,
    logLik : real
  }

  type particle_filter_result = {
    filteredMeans : Tensor.f64,
    filteredVars : Tensor.f64,
    ess : Tensor.f64,
    logLik : real,
    nResamples : int,
    rng : Random.gen
  }

  (* PSD square-root factor S (S S^T = M): uses Cholesky when SPD, else symmetric eigen square root. *)
  fun psdSqrtFactor (mMat : Tensor.f64, n : int) : Tensor.f64 =
    let
      val sym = Tensor.mul (Tensor.add (mMat, Tensor.transpose2d mMat), Tensor.scalar TensorDtype.f64 0.5)
    in
      Lapack.cholesky {uplo = Lapack.Lower} sym
      handle TensorError.TensorError _ =>
        let
          val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} sym
          val vRv = Tensor.toRealVector (Tensor.contiguous values)
          val uRv = Tensor.toRealVector (Tensor.contiguous vectors)
          val sRv = RealVector.tabulate (n * n, fn idx =>
            let
              val i = idx div n
              val j = idx mod n
              val lam = Real.max (0.0, RealVector.sub (vRv, j))
            in RealVector.sub (uRv, i * n + j) * Math.sqrt lam end)
          (* QR of S^T -> lower triangular factor L = R^T with L L^T = S S^T = M *)
          val sT = Tensor.transpose2d (Tensor.fromRealVector ([n, n], sRv))
          val {r, ...} = Lapack.qr {mode = Lapack.QrReduced} sT
        in Tensor.transpose2d r end
    end

  fun ensureLowerPosDiag (lMat : Tensor.f64, n : int) : Tensor.f64 =
    let
      val rv = Tensor.toRealVector (Tensor.contiguous lMat)
      val out = RealArray.tabulate (n * n, fn i => RealVector.sub (rv, i))
      fun colLp j =
        if j >= n then ()
        else
          let
            val diag = RealArray.sub (out, j * n + j)
          in
            if diag < 0.0 then
              let fun rowLp i = if i >= n then () else (RealArray.update (out, i * n + j, ~(RealArray.sub (out, i * n + j))); rowLp (i + 1))
              in rowLp j end
            else ();
            colLp (j + 1)
          end
      val () = colLp 0
    in Tensor.fromRealVector ([n, n], RealArray.vector out) end

  fun resolveTv (x : Tensor.f64 tv, t : int) : Tensor.f64 =
    case x of
      TimeInvariant m => m
    | TimeVarying v => Vector.sub (v, t)

  fun kalmanFilterSqrt (spec : ssm_spec) (y : Tensor.f64) : sqrt_kalman_result =
    translateBoundary (fn () =>
      let
        val () =
          if #diffuse spec then
            StatsError.fail (StatsError.UnsupportedOperation,
              "StateSpace.kalmanFilterSqrt: diffuse initialization not supported (use diffuse = false)")
          else ()
        val (n, p) =
          case Tensor.shape y of
            [r, c] => (r, c)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "StateSpace.kalmanFilterSqrt: y must be 2-D [n, p]")
        val m =
          case Tensor.shape (#a1 spec) of
            [k] => k
          | _ => StatsError.fail (StatsError.ShapeMismatch, "StateSpace.kalmanFilterSqrt: a1 must be 1-D [m]")
        val () =
          if n < 1 orelse p < 1 orelse m < 1 then
            StatsError.fail (StatsError.EmptyData, "StateSpace.kalmanFilterSqrt: empty dimension")
          else ()
        val yRv = Tensor.toRealVector (Tensor.contiguous y)
        val aInit = Tensor.toRealVector (Tensor.contiguous (#a1 spec))
        val () =
          if RealVector.all Real.isFinite aInit then ()
          else StatsError.fail (StatsError.NonFiniteInput, "StateSpace.kalmanFilterSqrt: non-finite a1")
        val sInit = ensureLowerPosDiag (psdSqrtFactor (#P1 spec, m), m)

        val filtStates = RealArray.array (n * m, 0.0)
        val filtSqrts = RealArray.array (n * m * m, 0.0)
        val filtCovs = RealArray.array (n * m * m, 0.0)
        val predStates = RealArray.array (n * m, 0.0)
        val predSqrts = RealArray.array (n * m * m, 0.0)
        val predCovs = RealArray.array (n * m * m, 0.0)
        val innovs = RealArray.array (n * p, nan)
        val innovCovs = RealArray.array (n * p * p, nan)
        val llTerms = RealArray.array (n, 0.0)

        fun gemmNN (a, b) = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = a, b = b, beta = 0.0, c = NONE}
        fun gemmNT (a, b) = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = a, b = b, beta = 0.0, c = NONE}

        fun storeVec (arr, off, rv) =
          let val len = RealVector.length rv
              fun lp i = if i >= len then () else (RealArray.update (arr, off + i, RealVector.sub (rv, i)); lp (i + 1))
          in lp 0 end

        fun step (t : int, aPred : RealVector.vector, sPred : Tensor.f64, totLl : real) : real =
          if t >= n then totLl
          else
            let
              val zT = resolveTv (#Z spec, t)
              val tT = resolveTv (#T spec, t)
              val rT = resolveTv (#R spec, t)
              val qT = resolveTv (#Q spec, t)
              val hT = resolveTv (#H spec, t)
              val rDim = Tensor.dim (qT, 0)
              val dVec =
                case #d spec of
                  NONE => RealVector.tabulate (p, fn _ => 0.0)
                | SOME dTv => Tensor.toRealVector (Tensor.contiguous (resolveTv (dTv, t)))
              val cVec =
                case #c spec of
                  NONE => RealVector.tabulate (m, fn _ => 0.0)
                | SOME cTv => Tensor.toRealVector (Tensor.contiguous (resolveTv (cTv, t)))
              val pPred = gemmNT (sPred, sPred)
              val () = (
                storeVec (predStates, t * m, aPred);
                storeVec (predSqrts, t * m * m, Tensor.toRealVector (Tensor.contiguous sPred));
                storeVec (predCovs, t * m * m, Tensor.toRealVector (Tensor.contiguous pPred))
              )
              (* Determine observed indices (finite entries of y[t, :]) *)
              val obsIdxList =
                let
                  fun lp (j, acc) =
                    if j >= p then List.rev acc
                    else
                      let val v = RealVector.sub (yRv, t * p + j)
                      in
                        if isInfReal v then
                          StatsError.fail (StatsError.NonFiniteInput, "StateSpace.kalmanFilterSqrt: Inf in y")
                        else if Real.isNan v then lp (j + 1, acc)
                        else lp (j + 1, j :: acc)
                      end
                in lp (0, []) end
              val obsIdxs = Vector.fromList obsIdxList
              val pObs = Vector.length obsIdxs

              val (aFilt, sFilt, llStep) =
                if pObs = 0 then (aPred, sPred, 0.0)
                else
                  let
                    val zFullRv = Tensor.toRealVector (Tensor.contiguous zT)
                    val hFullRv = Tensor.toRealVector (Tensor.contiguous hT)
                    val zObs = Tensor.fromRealVector ([pObs, m], RealVector.tabulate (pObs * m, fn idx =>
                      RealVector.sub (zFullRv, Vector.sub (obsIdxs, idx div m) * m + (idx mod m))))
                    val hObs = Tensor.fromRealVector ([pObs, pObs], RealVector.tabulate (pObs * pObs, fn idx =>
                      RealVector.sub (hFullRv, Vector.sub (obsIdxs, idx div pObs) * p + Vector.sub (obsIdxs, idx mod pObs))))
                    val hSqrt = psdSqrtFactor (hObs, pObs)
                    (* Innovation v = y_obs - Z_obs aPred - d_obs *)
                    val zObsRv = Tensor.toRealVector (Tensor.contiguous zObs)
                    val vObs = RealVector.tabulate (pObs, fn i =>
                      let
                        val jOrig = Vector.sub (obsIdxs, i)
                        fun dot (k, s) = if k >= m then s else dot (k + 1, s + RealVector.sub (zObsRv, i * m + k) * RealVector.sub (aPred, k))
                      in RealVector.sub (yRv, t * p + jOrig) - dot (0, 0.0) - RealVector.sub (dVec, jOrig) end)
                    (* Compound measurement pre-array A_meas [(pObs + m) x (pObs + m)]:
                       [ H^{1/2 T}       0       ]
                       [ S^T Z_obs^T     S^T     ] *)
                    val zs = gemmNN (zObs, sPred) (* [pObs, m] *)
                    val hSqrtTRv = Tensor.toRealVector (Tensor.contiguous (Tensor.transpose2d hSqrt))
                    val zsTRv = Tensor.toRealVector (Tensor.contiguous (Tensor.transpose2d zs))
                    val sTRv = Tensor.toRealVector (Tensor.contiguous (Tensor.transpose2d sPred))
                    val dimM = pObs + m
                    val preArr = RealArray.array (dimM * dimM, 0.0)
                    val () =
                      let
                        fun iLp i =
                          if i >= pObs then ()
                          else
                            let fun jLp j = if j >= pObs then () else (RealArray.update (preArr, i * dimM + j, RealVector.sub (hSqrtTRv, i * pObs + j)); jLp (j + 1))
                            in jLp 0; iLp (i + 1) end
                        fun iLp2 i =
                          if i >= m then ()
                          else (
                            let fun jLp j = if j >= pObs then () else (RealArray.update (preArr, (pObs + i) * dimM + j, RealVector.sub (zsTRv, i * pObs + j)); jLp (j + 1)) in jLp 0 end;
                            let fun jLp j = if j >= m then () else (RealArray.update (preArr, (pObs + i) * dimM + (pObs + j), RealVector.sub (sTRv, i * m + j)); jLp (j + 1)) in jLp 0 end;
                            iLp2 (i + 1)
                          )
                      in iLp 0; iLp2 0 end
                    val preT = Tensor.fromRealVector ([dimM, dimM], RealArray.vector preArr)
                    val {r = rPost, ...} = Lapack.qr {mode = Lapack.QrReduced} preT
                    val r11 = Tensor.slice (rPost, [Tensor.Range {start = SOME 0, stop = SOME pObs, step = SOME 1},
                                                    Tensor.Range {start = SOME 0, stop = SOME pObs, step = SOME 1}])
                    val r12 = Tensor.slice (rPost, [Tensor.Range {start = SOME 0, stop = SOME pObs, step = SOME 1},
                                                    Tensor.Range {start = SOME pObs, stop = SOME dimM, step = SOME 1}])
                    val r22 = Tensor.slice (rPost, [Tensor.Range {start = SOME pObs, stop = SOME dimM, step = SOME 1},
                                                    Tensor.Range {start = SOME pObs, stop = SOME dimM, step = SOME 1}])
                    val fChol = ensureLowerPosDiag (Tensor.transpose2d r11, pObs)
                    (* Ensure matching row signs between r11 and r12 by solving directly against r11^T *)
                    val r11TRv = Tensor.toRealVector (Tensor.contiguous (Tensor.transpose2d r11))
                    val () =
                      let
                        fun chk i =
                          if i >= pObs then ()
                          else if Real.abs (RealVector.sub (r11TRv, i * pObs + i)) <= 1.0e~14 then
                            StatsError.fail (StatsError.SingularMatrix, "StateSpace.kalmanFilterSqrt: singular innovation covariance")
                          else chk (i + 1)
                      in chk 0 end
                    (* Solve R11^T w = vObs, then aFilt = aPred + R12^T w *)
                    val wT = Lapack.solveTriangular {uplo = Lapack.Upper, trans = Blas.Trans, unitDiag = false}
                               (r11, Tensor.fromRealVector ([pObs], vObs))
                    val wRv = Tensor.toRealVector (Tensor.contiguous wT)
                    val corrT = Blas.mv (Tensor.transpose2d r12, wT)
                    val corrRv = Tensor.toRealVector (Tensor.contiguous corrT)
                    val aF = RealVector.tabulate (m, fn i => RealVector.sub (aPred, i) + RealVector.sub (corrRv, i))
                    val sF = ensureLowerPosDiag (Tensor.transpose2d r22, m)
                    val fMat = gemmNT (fChol, fChol)
                    val fMatRv = Tensor.toRealVector (Tensor.contiguous fMat)
                    val fCholRv = Tensor.toRealVector (Tensor.contiguous fChol)
                    val logDetF =
                      let fun lp (i, acc) = if i >= pObs then 2.0 * acc else lp (i + 1, acc + Math.ln (RealVector.sub (fCholRv, i * pObs + i)))
                      in lp (0, 0.0) end
                    val quadF = RealVector.foldl (fn (v, s) => s + v * v) 0.0 wRv
                    val ll = ~0.5 * (Real.fromInt pObs * lnTwoPi + logDetF + quadF)
                    (* Scatter innovations and innovation covariance into full [p] / [p, p] slots *)
                    val () =
                      let
                        fun iLp i =
                          if i >= pObs then ()
                          else
                            let val oi = Vector.sub (obsIdxs, i)
                            in
                              RealArray.update (innovs, t * p + oi, RealVector.sub (vObs, i));
                              let fun jLp j =
                                if j >= pObs then ()
                                else (RealArray.update (innovCovs, t * p * p + oi * p + Vector.sub (obsIdxs, j), RealVector.sub (fMatRv, i * pObs + j)); jLp (j + 1))
                              in jLp 0 end;
                              iLp (i + 1)
                            end
                      in iLp 0 end
                  in
                    (aF, sF, ll)
                  end

              val pFilt = gemmNT (sFilt, sFilt)
              val () = (
                storeVec (filtStates, t * m, aFilt);
                storeVec (filtSqrts, t * m * m, Tensor.toRealVector (Tensor.contiguous sFilt));
                storeVec (filtCovs, t * m * m, Tensor.toRealVector (Tensor.contiguous pFilt));
                RealArray.update (llTerms, t, llStep)
              )

              (* Time update via QR of [S_filt^T T^T; Q^{1/2 T} R^T] *)
              val aNextT = Blas.mv (tT, Tensor.fromRealVector ([m], aFilt))
              val aNextRv = Tensor.toRealVector (Tensor.contiguous aNextT)
              val aNext = RealVector.tabulate (m, fn i => RealVector.sub (aNextRv, i) + RealVector.sub (cVec, i))
              val ts = gemmNN (tT, sFilt) (* [m, m] *)
              val qSqrt = psdSqrtFactor (qT, rDim)
              val rq = gemmNN (rT, qSqrt) (* [m, rDim] *)
              val tsT = Tensor.transpose2d ts (* [m, m] *)
              val rqT = Tensor.transpose2d rq (* [rDim, m] *)
              val prePred = Tensor.concat {axis = 0} [tsT, rqT]
              val {r = rPred, ...} = Lapack.qr {mode = Lapack.QrReduced} prePred
              val sNext = ensureLowerPosDiag (Tensor.transpose2d rPred, m)
            in
              step (t + 1, aNext, sNext, totLl + llStep)
            end

        val totLl = step (0, aInit, sInit, 0.0)
      in
        {
          filteredStates = Tensor.fromRealVector ([n, m], RealArray.vector filtStates),
          filteredSqrtCov = Tensor.fromRealVector ([n, m, m], RealArray.vector filtSqrts),
          filteredCov = Tensor.fromRealVector ([n, m, m], RealArray.vector filtCovs),
          predictedStates = Tensor.fromRealVector ([n, m], RealArray.vector predStates),
          predictedSqrtCov = Tensor.fromRealVector ([n, m, m], RealArray.vector predSqrts),
          predictedCov = Tensor.fromRealVector ([n, m, m], RealArray.vector predCovs),
          innovations = Tensor.fromRealVector ([n, p], RealArray.vector innovs),
          innovationCov = Tensor.fromRealVector ([n, p, p], RealArray.vector innovCovs),
          logLik = totLl,
          logLikTerms = Tensor.fromRealVector ([n], RealArray.vector llTerms)
        }
      end)

  fun fdJacobian (fnEval : RealVector.vector -> RealVector.vector, x : RealVector.vector, outDim : int) : Tensor.f64 =
    let
      val inDim = RealVector.length x
      val arr = RealArray.array (outDim * inDim, 0.0)
      fun colLp j =
        if j >= inDim then ()
        else
          let
            val xj = RealVector.sub (x, j)
            val eps = 1.0e~6 * Real.max (1.0, Real.abs xj)
            val xp = RealVector.tabulate (inDim, fn k => if k = j then xj + eps else RealVector.sub (x, k))
            val xm = RealVector.tabulate (inDim, fn k => if k = j then xj - eps else RealVector.sub (x, k))
            val fp = fnEval xp
            val fm = fnEval xm
            fun rowLp i =
              if i >= outDim then ()
              else (RealArray.update (arr, i * inDim + j, (RealVector.sub (fp, i) - RealVector.sub (fm, i)) / (2.0 * eps)); rowLp (i + 1))
          in rowLp 0; colLp (j + 1) end
      val () = colLp 0
    in Tensor.fromRealVector ([outDim, inDim], RealArray.vector arr) end

  fun ekfFilter {transFn = f, obsFn = h, transJac = fJac, obsJac = hJac, Q, H, a1, P1} (y : Tensor.f64) : nonlinear_filter_result =
    translateBoundary (fn () =>
      let
        val (n, p) =
          case Tensor.shape y of
            [r, c] => (r, c)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "StateSpace.ekfFilter: y must be 2-D [n, p]")
        val m =
          case Tensor.shape a1 of
            [k] => k
          | _ => StatsError.fail (StatsError.ShapeMismatch, "StateSpace.ekfFilter: a1 must be 1-D [m]")
        val yRv = Tensor.toRealVector (Tensor.contiguous y)
        val a0 = Tensor.toRealVector (Tensor.contiguous a1)
        val eyeM = Tensor.identity TensorDtype.f64 m
        fun gemmNN (a, b) = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = a, b = b, beta = 0.0, c = NONE}
        fun gemmNT (a, b) = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = a, b = b, beta = 0.0, c = NONE}
        fun symMat mat = Tensor.mul (Tensor.add (mat, Tensor.transpose2d mat), Tensor.scalar TensorDtype.f64 0.5)

        val filtStates = RealArray.array (n * m, 0.0)
        val filtCovs = RealArray.array (n * m * m, 0.0)
        val predStates = RealArray.array (n * m, 0.0)
        val predCovs = RealArray.array (n * m * m, 0.0)
        val innovs = RealArray.array (n * p, nan)
        val innovCovs = RealArray.array (n * p * p, nan)

        fun put (arr, off, rv) =
          let val len = RealVector.length rv
              fun lp i = if i >= len then () else (RealArray.update (arr, off + i, RealVector.sub (rv, i)); lp (i + 1))
          in lp 0 end

        fun step (t : int, aPred : RealVector.vector, pPred : Tensor.f64, totLl : real) : real =
          if t >= n then totLl
          else
            let
              val () = (put (predStates, t * m, aPred); put (predCovs, t * m * m, Tensor.toRealVector (Tensor.contiguous pPred)))
              val yPred = h (aPred, t)
              val hMat =
                case hJac of
                  SOME hj => hj (aPred, t)
                | NONE => fdJacobian (fn x => h (x, t), aPred, p)
              val obsList =
                let
                  fun lp (j, acc) =
                    if j >= p then List.rev acc
                    else
                      let val v = RealVector.sub (yRv, t * p + j)
                      in if Real.isNan v then lp (j + 1, acc) else lp (j + 1, j :: acc) end
                in lp (0, []) end
              val obs = Vector.fromList obsList
              val pObs = Vector.length obs
              val (aFilt, pFilt, llAdd) =
                if pObs = 0 then (aPred, pPred, 0.0)
                else
                  let
                    val hAllRv = Tensor.toRealVector (Tensor.contiguous hMat)
                    val rAllRv = Tensor.toRealVector (Tensor.contiguous H)
                    val hObs = Tensor.fromRealVector ([pObs, m], RealVector.tabulate (pObs * m, fn idx =>
                      RealVector.sub (hAllRv, Vector.sub (obs, idx div m) * m + (idx mod m))))
                    val rObs = Tensor.fromRealVector ([pObs, pObs], RealVector.tabulate (pObs * pObs, fn idx =>
                      RealVector.sub (rAllRv, Vector.sub (obs, idx div pObs) * p + Vector.sub (obs, idx mod pObs))))
                    val vObs = RealVector.tabulate (pObs, fn i =>
                      let val oi = Vector.sub (obs, i)
                      in RealVector.sub (yRv, t * p + oi) - RealVector.sub (yPred, oi) end)
                    val pHt = gemmNT (pPred, hObs) (* [m, pObs] *)
                    val fMat = symMat (Tensor.add (gemmNN (hObs, pHt), rObs))
                    val fChol =
                      Lapack.cholesky {uplo = Lapack.Lower} fMat
                      handle TensorError.TensorError _ =>
                        StatsError.fail (StatsError.SingularMatrix, "StateSpace.ekfFilter: singular innovation covariance")
                    val fInv = Lapack.choleskyInv {uplo = Lapack.Lower} fChol
                    val kGain = gemmNN (pHt, fInv) (* [m, pObs] *)
                    val kv = Tensor.toRealVector (Tensor.contiguous (Blas.mv (kGain, Tensor.fromRealVector ([pObs], vObs))))
                    val aF = RealVector.tabulate (m, fn i => RealVector.sub (aPred, i) + RealVector.sub (kv, i))
                    (* Joseph-stabilized covariance update *)
                    val ikh = Tensor.sub (eyeM, gemmNN (kGain, hObs))
                    val pF = symMat (Tensor.add (gemmNN (gemmNN (ikh, pPred), Tensor.transpose2d ikh),
                                                 gemmNN (gemmNN (kGain, rObs), Tensor.transpose2d kGain)))
                    val wT = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false}
                               (fChol, Tensor.fromRealVector ([pObs], vObs))
                    val wRv = Tensor.toRealVector (Tensor.contiguous wT)
                    val fcRv = Tensor.toRealVector (Tensor.contiguous fChol)
                    val logDet =
                      let fun lp (i, acc) = if i >= pObs then 2.0 * acc else lp (i + 1, acc + Math.ln (RealVector.sub (fcRv, i * pObs + i)))
                      in lp (0, 0.0) end
                    val quad = RealVector.foldl (fn (v, s) => s + v * v) 0.0 wRv
                    val ll = ~0.5 * (Real.fromInt pObs * lnTwoPi + logDet + quad)
                    val fRv = Tensor.toRealVector (Tensor.contiguous fMat)
                    val () =
                      let
                        fun iLp i =
                          if i >= pObs then ()
                          else
                            let val oi = Vector.sub (obs, i)
                            in
                              RealArray.update (innovs, t * p + oi, RealVector.sub (vObs, i));
                              let fun jLp j = if j >= pObs then () else (RealArray.update (innovCovs, t * p * p + oi * p + Vector.sub (obs, j), RealVector.sub (fRv, i * pObs + j)); jLp (j + 1)) in jLp 0 end;
                              iLp (i + 1)
                            end
                      in iLp 0 end
                  in (aF, pF, ll) end
              val () = (put (filtStates, t * m, aFilt); put (filtCovs, t * m * m, Tensor.toRealVector (Tensor.contiguous pFilt)))
              (* Predict step *)
              val aNext = f (aFilt, t)
              val fMatJ =
                case fJac of
                  SOME fj => fj (aFilt, t)
                | NONE => fdJacobian (fn x => f (x, t), aFilt, m)
              val pNext = symMat (Tensor.add (gemmNT (gemmNN (fMatJ, pFilt), fMatJ), Q))
            in step (t + 1, aNext, pNext, totLl + llAdd) end

        val totLl = step (0, a0, symMat P1, 0.0)
      in
        {
          filteredStates = Tensor.fromRealVector ([n, m], RealArray.vector filtStates),
          filteredCov = Tensor.fromRealVector ([n, m, m], RealArray.vector filtCovs),
          predictedStates = Tensor.fromRealVector ([n, m], RealArray.vector predStates),
          predictedCov = Tensor.fromRealVector ([n, m, m], RealArray.vector predCovs),
          innovations = Tensor.fromRealVector ([n, p], RealArray.vector innovs),
          innovationCov = Tensor.fromRealVector ([n, p, p], RealArray.vector innovCovs),
          logLik = totLl
        }
      end)

  fun ukfFilter {transFn = f, obsFn = h, Q, H, a1, P1, alpha, beta, kappa} (y : Tensor.f64) : nonlinear_filter_result =
    translateBoundary (fn () =>
      let
        val (n, p) =
          case Tensor.shape y of
            [r, c] => (r, c)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "StateSpace.ukfFilter: y must be 2-D [n, p]")
        val m =
          case Tensor.shape a1 of
            [k] => k
          | _ => StatsError.fail (StatsError.ShapeMismatch, "StateSpace.ukfFilter: a1 must be 1-D [m]")
        val () =
          if not (Real.isFinite alpha) orelse alpha <= 0.0
             orelse not (Real.isFinite beta) orelse not (Real.isFinite kappa) then
            StatsError.fail (StatsError.InvalidConfig, "StateSpace.ukfFilter: invalid alpha/beta/kappa")
          else ()
        val rM = Real.fromInt m
        val lambda = alpha * alpha * (rM + kappa) - rM
        val scale = Math.sqrt (Real.max (1.0e~12, rM + lambda))
        val nSig = 2 * m + 1
        val wm = RealVector.tabulate (nSig, fn i => if i = 0 then lambda / (rM + lambda) else 0.5 / (rM + lambda))
        val wc = RealVector.tabulate (nSig, fn i =>
          if i = 0 then lambda / (rM + lambda) + (1.0 - alpha * alpha + beta) else 0.5 / (rM + lambda))

        val yRv = Tensor.toRealVector (Tensor.contiguous y)
        val a0 = Tensor.toRealVector (Tensor.contiguous a1)
        val qRv = Tensor.toRealVector (Tensor.contiguous Q)
        val hRv = Tensor.toRealVector (Tensor.contiguous H)
        fun symMat mat = Tensor.mul (Tensor.add (mat, Tensor.transpose2d mat), Tensor.scalar TensorDtype.f64 0.5)
        fun gemmNN (a, b) = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = a, b = b, beta = 0.0, c = NONE}
        fun gemmNT (a, b) = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = a, b = b, beta = 0.0, c = NONE}

        fun sigmaPoints (mean : RealVector.vector, cov : Tensor.f64) : RealVector.vector vector =
          let
            val lMat = psdSqrtFactor (cov, m)
            val lRv = Tensor.toRealVector (Tensor.contiguous lMat)
          in
            Vector.tabulate (nSig, fn idx =>
              if idx = 0 then mean
              else if idx <= m then
                let val c = idx - 1
                in RealVector.tabulate (m, fn i => RealVector.sub (mean, i) + scale * RealVector.sub (lRv, i * m + c)) end
              else
                let val c = idx - 1 - m
                in RealVector.tabulate (m, fn i => RealVector.sub (mean, i) - scale * RealVector.sub (lRv, i * m + c)) end)
          end

        fun weightedMean (pts : RealVector.vector vector, dim : int) : RealVector.vector =
          RealVector.tabulate (dim, fn j =>
            let fun lp (k, acc) = if k >= nSig then acc else lp (k + 1, acc + RealVector.sub (wm, k) * RealVector.sub (Vector.sub (pts, k), j))
            in lp (0, 0.0) end)

        fun weightedCov (ptsA : RealVector.vector vector, muA : RealVector.vector, dimA : int,
                         ptsB : RealVector.vector vector, muB : RealVector.vector, dimB : int,
                         noiseOpt : RealVector.vector option) : Tensor.f64 =
          let
            val arr = RealArray.array (dimA * dimB, 0.0)
            val () =
              case noiseOpt of
                NONE => ()
              | SOME nr =>
                  let fun lp idx = if idx >= dimA * dimB then () else (RealArray.update (arr, idx, RealVector.sub (nr, idx)); lp (idx + 1))
                  in lp 0 end
            fun kLp k =
              if k >= nSig then ()
              else
                let
                  val w = RealVector.sub (wc, k)
                  val pa = Vector.sub (ptsA, k)
                  val pb = Vector.sub (ptsB, k)
                  fun iLp i =
                    if i >= dimA then ()
                    else
                      let val da = RealVector.sub (pa, i) - RealVector.sub (muA, i)
                          fun jLp j =
                            if j >= dimB then ()
                            else (RealArray.update (arr, i * dimB + j, RealArray.sub (arr, i * dimB + j) + w * da * (RealVector.sub (pb, j) - RealVector.sub (muB, j))); jLp (j + 1))
                      in jLp 0; iLp (i + 1) end
                in iLp 0; kLp (k + 1) end
            val () = kLp 0
          in Tensor.fromRealVector ([dimA, dimB], RealArray.vector arr) end

        val filtStates = RealArray.array (n * m, 0.0)
        val filtCovs = RealArray.array (n * m * m, 0.0)
        val predStates = RealArray.array (n * m, 0.0)
        val predCovs = RealArray.array (n * m * m, 0.0)
        val innovs = RealArray.array (n * p, nan)
        val innovCovs = RealArray.array (n * p * p, nan)

        fun put (arr, off, rv) =
          let val len = RealVector.length rv
              fun lp i = if i >= len then () else (RealArray.update (arr, off + i, RealVector.sub (rv, i)); lp (i + 1))
          in lp 0 end

        fun step (t : int, aPred : RealVector.vector, pPred : Tensor.f64, totLl : real) : real =
          if t >= n then totLl
          else
            let
              val () = (put (predStates, t * m, aPred); put (predCovs, t * m * m, Tensor.toRealVector (Tensor.contiguous pPred)))
              val sigX = sigmaPoints (aPred, pPred)
              val sigY = Vector.map (fn x => h (x, t)) sigX
              val yPred = weightedMean (sigY, p)
              val obsList =
                let
                  fun lp (j, acc) =
                    if j >= p then List.rev acc
                    else if Real.isNan (RealVector.sub (yRv, t * p + j)) then lp (j + 1, acc)
                    else lp (j + 1, j :: acc)
                in lp (0, []) end
              val obs = Vector.fromList obsList
              val pObs = Vector.length obs
              val (aFilt, pFilt, llAdd) =
                if pObs = 0 then (aPred, pPred, 0.0)
                else
                  let
                    val sigYObs = Vector.map (fn yv => RealVector.tabulate (pObs, fn i => RealVector.sub (yv, Vector.sub (obs, i)))) sigY
                    val yPredObs = RealVector.tabulate (pObs, fn i => RealVector.sub (yPred, Vector.sub (obs, i)))
                    val hObsRv = RealVector.tabulate (pObs * pObs, fn idx =>
                      RealVector.sub (hRv, Vector.sub (obs, idx div pObs) * p + Vector.sub (obs, idx mod pObs)))
                    val fMat = symMat (weightedCov (sigYObs, yPredObs, pObs, sigYObs, yPredObs, pObs, SOME hObsRv))
                    val pXy = weightedCov (sigX, aPred, m, sigYObs, yPredObs, pObs, NONE)
                    val fChol =
                      Lapack.cholesky {uplo = Lapack.Lower} fMat
                      handle TensorError.TensorError _ =>
                        StatsError.fail (StatsError.SingularMatrix, "StateSpace.ukfFilter: singular innovation covariance")
                    val fInv = Lapack.choleskyInv {uplo = Lapack.Lower} fChol
                    val kGain = gemmNN (pXy, fInv)
                    val vObs = RealVector.tabulate (pObs, fn i =>
                      RealVector.sub (yRv, t * p + Vector.sub (obs, i)) - RealVector.sub (yPredObs, i))
                    val kv = Tensor.toRealVector (Tensor.contiguous (Blas.mv (kGain, Tensor.fromRealVector ([pObs], vObs))))
                    val aF = RealVector.tabulate (m, fn i => RealVector.sub (aPred, i) + RealVector.sub (kv, i))
                    val pFRaw = symMat (Tensor.sub (pPred, gemmNT (gemmNN (kGain, fMat), kGain)))
                    val sF = psdSqrtFactor (pFRaw, m)
                    val pF = gemmNT (sF, sF)
                    val wT = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false}
                               (fChol, Tensor.fromRealVector ([pObs], vObs))
                    val wRv = Tensor.toRealVector (Tensor.contiguous wT)
                    val fcRv = Tensor.toRealVector (Tensor.contiguous fChol)
                    val logDet =
                      let fun lp (i, acc) = if i >= pObs then 2.0 * acc else lp (i + 1, acc + Math.ln (RealVector.sub (fcRv, i * pObs + i)))
                      in lp (0, 0.0) end
                    val quad = RealVector.foldl (fn (v, s) => s + v * v) 0.0 wRv
                    val ll = ~0.5 * (Real.fromInt pObs * lnTwoPi + logDet + quad)
                    val fRv = Tensor.toRealVector (Tensor.contiguous fMat)
                    val () =
                      let
                        fun iLp i =
                          if i >= pObs then ()
                          else
                            let val oi = Vector.sub (obs, i)
                            in
                              RealArray.update (innovs, t * p + oi, RealVector.sub (vObs, i));
                              let fun jLp j = if j >= pObs then () else (RealArray.update (innovCovs, t * p * p + oi * p + Vector.sub (obs, j), RealVector.sub (fRv, i * pObs + j)); jLp (j + 1)) in jLp 0 end;
                              iLp (i + 1)
                            end
                      in iLp 0 end
                  in (aF, pF, ll) end
              val () = (put (filtStates, t * m, aFilt); put (filtCovs, t * m * m, Tensor.toRealVector (Tensor.contiguous pFilt)))
              (* Predict via sigma points propagated through f *)
              val sigF = sigmaPoints (aFilt, pFilt)
              val sigNext = Vector.map (fn x => f (x, t)) sigF
              val aNext = weightedMean (sigNext, m)
              val pNext = symMat (weightedCov (sigNext, aNext, m, sigNext, aNext, m, SOME qRv))
            in step (t + 1, aNext, pNext, totLl + llAdd) end

        val totLl = step (0, a0, symMat P1, 0.0)
      in
        {
          filteredStates = Tensor.fromRealVector ([n, m], RealArray.vector filtStates),
          filteredCov = Tensor.fromRealVector ([n, m, m], RealArray.vector filtCovs),
          predictedStates = Tensor.fromRealVector ([n, m], RealArray.vector predStates),
          predictedCov = Tensor.fromRealVector ([n, m, m], RealArray.vector predCovs),
          innovations = Tensor.fromRealVector ([n, p], RealArray.vector innovs),
          innovationCov = Tensor.fromRealVector ([n, p, p], RealArray.vector innovCovs),
          logLik = totLl
        }
      end)

  fun particleFilter {
    limits : StatsLimits.t,
    stateDim : int,
    nParticles : int,
    essThreshold : real,
    initDraw : Random.gen -> RealVector.vector * Random.gen,
    stepState : RealVector.vector * int * Random.gen -> RealVector.vector * Random.gen,
    obsLogLik : RealVector.vector * RealVector.vector * int -> real,
    rng : Random.gen
  } (y : Tensor.f64) : particle_filter_result =
    translateBoundary (fn () =>
      let
        val () = StatsLimits.validate limits
        val (n, p) =
          case Tensor.shape y of
            [r, c] => (r, c)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "StateSpace.particleFilter: y must be 2-D [n, p]")
        val () =
          if stateDim < 1 orelse nParticles < 2 then
            StatsError.fail (StatsError.InvalidConfig, "StateSpace.particleFilter: require stateDim >= 1 and nParticles >= 2")
          else if not (Real.isFinite essThreshold) orelse essThreshold < 0.0 orelse essThreshold > 1.0 then
            StatsError.fail (StatsError.InvalidConfig, "StateSpace.particleFilter: essThreshold must lie in [0, 1]")
          else if IntInf.> (IntInf.* (IntInf.fromInt n, IntInf.fromInt nParticles), IntInf.fromInt (#maxDraws limits)) then
            StatsError.fail (StatsError.LimitExceeded, "StateSpace.particleFilter: n * nParticles exceeds maxDraws")
          else ()
        val yRv = Tensor.toRealVector (Tensor.contiguous y)
        val rNp = Real.fromInt nParticles
        val logUnifW = ~(Math.ln rNp)

        (* Draw initial particle cloud *)
        val (initParts, g0) =
          let
            val arr = Array.array (nParticles, RealVector.fromList [])
            fun lp (k, g) =
              if k >= nParticles then (Array.vector arr, g)
              else
                let val (x, g') = initDraw g
                in Array.update (arr, k, x); lp (k + 1, g') end
          in lp (0, rng) end
        val initLogW = RealVector.tabulate (nParticles, fn _ => logUnifW)

        val meansArr = RealArray.array (n * stateDim, 0.0)
        val varsArr = RealArray.array (n * stateDim, 0.0)
        val essArr = RealArray.array (n, 0.0)

        fun systematicResample (parts : RealVector.vector vector, weights : RealVector.vector, g : Random.gen)
            : RealVector.vector vector * Random.gen =
          let
            val (u0Raw, g') = Random.real g
            val u0 = u0Raw / rNp
            val out = Array.array (nParticles, Vector.sub (parts, 0))
            fun lp (i, j, cdf) =
              if i >= nParticles then ()
              else
                let
                  val u = u0 + Real.fromInt i / rNp
                  fun adv (jj, c) =
                    if jj >= nParticles - 1 orelse u <= c then (jj, c)
                    else adv (jj + 1, c + RealVector.sub (weights, jj + 1))
                  val (jNew, cNew) = adv (j, cdf)
                in
                  Array.update (out, i, Vector.sub (parts, jNew));
                  lp (i + 1, jNew, cNew)
                end
            val () = lp (0, 0, RealVector.sub (weights, 0))
          in (Array.vector out, g') end

        fun timeLp (t : int, parts : RealVector.vector vector, logW : RealVector.vector,
                    totLl : real, nRes : int, g : Random.gen) : real * int * Random.gen =
          if t >= n then (totLl, nRes, g)
          else
            let
              (* Propagate particles for t > 0 *)
              val (propParts, g1) =
                if t = 0 then (parts, g)
                else
                  let
                    val arr = Array.array (nParticles, Vector.sub (parts, 0))
                    fun lp (k, curG) =
                      if k >= nParticles then (Array.vector arr, curG)
                      else
                        let val (xNew, g') = stepState (Vector.sub (parts, k), t, curG)
                        in Array.update (arr, k, xNew); lp (k + 1, g') end
                  in lp (0, g) end
              val yt = RealVector.tabulate (p, fn j => RealVector.sub (yRv, t * p + j))
              (* Weight update *)
              val unnormLogW = RealVector.tabulate (nParticles, fn k =>
                RealVector.sub (logW, k) + obsLogLik (Vector.sub (propParts, k), yt, t))
              val maxLw = RealVector.foldl Real.max Real.negInf unnormLogW
              val sumExp = RealVector.foldl (fn (lw, acc) => acc + Math.exp (lw - maxLw)) 0.0 unnormLogW
              val lse = maxLw + Math.ln (Real.max (1.0e~300, sumExp))
              val weights = RealVector.tabulate (nParticles, fn k => Math.exp (RealVector.sub (unnormLogW, k) - lse))
              val normLogW = RealVector.tabulate (nParticles, fn k => RealVector.sub (unnormLogW, k) - lse)
              val sumW2 = RealVector.foldl (fn (w, s) => s + w * w) 0.0 weights
              val essVal = if sumW2 <= 1.0e~300 then 0.0 else 1.0 / sumW2
              val () = RealArray.update (essArr, t, essVal)
              (* Posterior mean & variance *)
              val () =
                let
                  fun jLp j =
                    if j >= stateDim then ()
                    else
                      let
                        fun mLp (k, s) =
                          if k >= nParticles then s
                          else mLp (k + 1, s + RealVector.sub (weights, k) * RealVector.sub (Vector.sub (propParts, k), j))
                        val mu = mLp (0, 0.0)
                        fun vLp (k, s) =
                          if k >= nParticles then s
                          else
                            let val d = RealVector.sub (Vector.sub (propParts, k), j) - mu
                            in vLp (k + 1, s + RealVector.sub (weights, k) * d * d) end
                      in
                        RealArray.update (meansArr, t * stateDim + j, mu);
                        RealArray.update (varsArr, t * stateDim + j, vLp (0, 0.0));
                        jLp (j + 1)
                      end
                in jLp 0 end
              val (nextParts, nextLogW, nextRes, g2) =
                if essVal < essThreshold * rNp then
                  let val (rp, g') = systematicResample (propParts, weights, g1)
                  in (rp, initLogW, nRes + 1, g') end
                else (propParts, normLogW, nRes, g1)
            in
              timeLp (t + 1, nextParts, nextLogW, totLl + lse, nextRes, g2)
            end

        val (totLl, nResamples, rngFin) = timeLp (0, initParts, initLogW, 0.0, 0, g0)
      in
        {
          filteredMeans = Tensor.fromRealVector ([n, stateDim], RealArray.vector meansArr),
          filteredVars = Tensor.fromRealVector ([n, stateDim], RealArray.vector varsArr),
          ess = Tensor.fromRealVector ([n], RealArray.vector essArr),
          logLik = totLl,
          nResamples = nResamples,
          rng = rngFin
        }
      end)
end
