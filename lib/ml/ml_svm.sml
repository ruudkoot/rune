(* Support vector machines: LIBSVM SMO (`Svc`, `NuSvc`, `Svr`, `NuSvr`,
   `OneClassSvm`) and LIBLINEAR coordinate descent (`LinearSvc`, `LinearSvr`).

   Implements: ML_SVM *)
structure MlSvm :> ML_SVM =
struct
  datatype kernel =
      LinearKernel
    | RbfKernel of real option
    | PolyKernel of {degree : int, gamma : real option, coef0 : real}
    | SigmoidKernel of {gamma : real option, coef0 : real}
    | PrecomputedKernel

  datatype linear_loss = L1Hinge | L2SquaredHinge
  datatype linear_penalty = PenaltyL2 | PenaltyL1

  type svc_config = {
    c : real,
    kernel : kernel,
    tol : real,
    maxIter : int,
    shrinking : bool,
    cacheSizeMb : real,
    probability : bool,
    seed : Word64.word
  }

  type svr_config = {
    c : real,
    epsilon : real,
    kernel : kernel,
    tol : real,
    maxIter : int,
    shrinking : bool,
    cacheSizeMb : real
  }

  type linear_config = {
    c : real,
    loss : linear_loss,
    penalty : linear_penalty,
    fitIntercept : bool,
    tol : real,
    maxIter : int,
    seed : Word64.word
  }

  type svc_model = {
    classes : Tensor.i64,
    nSupport : Tensor.i64,
    supportIdx : Tensor.i64,
    supportVectors : Tensor.f64,
    dualCoef : Tensor.f64,
    intercept : Tensor.f64,
    kernel : kernel,
    nTrainFeatures : int,
    probA : Tensor.f64 option,
    probB : Tensor.f64 option,
    kktViolation : real
  }

  type nu_svc_model = {
    svc : svc_model
  }

  type svr_model = {
    supportIdx : Tensor.i64,
    supportVectors : Tensor.f64,
    dualCoef : Tensor.f64,
    intercept : real,
    kernel : kernel,
    nTrainFeatures : int,
    kktViolation : real
  }

  type nu_svr_model = {
    svr : svr_model
  }

  type one_class_model = {
    supportIdx : Tensor.i64,
    supportVectors : Tensor.f64,
    dualCoef : Tensor.f64,
    intercept : real,
    kernel : kernel,
    nTrainFeatures : int,
    kktViolation : real
  }

  type linear_svc_model = {
    classes : Tensor.i64,
    coef : Tensor.f64,
    intercept : Tensor.f64,
    nFeatures : int
  }

  type linear_svr_model = {
    coef : Tensor.f64,
    intercept : real,
    nFeatures : int
  }

  val defaultSvcConfig : svc_config = {
    c = 1.0,
    kernel = RbfKernel NONE,
    tol = 1.0e~3,
    maxIter = 100000,
    shrinking = true,
    cacheSizeMb = 200.0,
    probability = false,
    seed = 0w0
  }

  val defaultSvrConfig : svr_config = {
    c = 1.0,
    epsilon = 0.1,
    kernel = RbfKernel NONE,
    tol = 1.0e~3,
    maxIter = 100000,
    shrinking = true,
    cacheSizeMb = 200.0
  }

  val defaultLinearConfig : linear_config = {
    c = 1.0,
    loss = L2SquaredHinge,
    penalty = PenaltyL2,
    fitIntercept = true,
    tol = 1.0e~4,
    maxIter = 1000,
    seed = 0w0
  }

  (* ---- General Validation & Numeric Utilities ---- *)

  val tauEps : real = 1.0e~12

  fun checkPositiveFinite (name : string, v : real) : unit =
    if not (Real.isFinite v) orelse v <= 0.0 then
      MlError.fail (MlError.InvalidConfig, name ^ " must be finite and > 0")
    else ()

  fun checkNonNegFinite (name : string, v : real) : unit =
    if not (Real.isFinite v) orelse v < 0.0 then
      MlError.fail (MlError.InvalidConfig, name ^ " must be finite and >= 0")
    else ()

  fun checkMaxIter (m : int) : unit =
    if m < 1 then
      MlError.fail (MlError.InvalidConfig, "maxIter must be >= 1")
    else if m > #maxIter MlError.defaultLimits then
      MlError.fail (MlError.LimitExceeded, "maxIter exceeds defaultLimits")
    else ()

  fun checkNu (nu : real) : unit =
    if not (Real.isFinite nu) orelse nu <= 0.0 orelse nu > 1.0 then
      MlError.fail (MlError.InvalidConfig, "nu must be finite and in (0, 1]")
    else ()

  fun checkKernelSpec (k : kernel) : unit =
    case k of
      LinearKernel => ()
    | PrecomputedKernel => ()
    | RbfKernel NONE => ()
    | RbfKernel (SOME g) => checkPositiveFinite ("gamma", g)
    | PolyKernel {degree, gamma, coef0} =>
        (if degree < 1 then
           MlError.fail (MlError.InvalidConfig, "PolyKernel degree must be >= 1")
         else ();
         (case gamma of SOME g => checkPositiveFinite ("gamma", g) | NONE => ());
         if not (Real.isFinite coef0) then
           MlError.fail (MlError.InvalidConfig, "PolyKernel coef0 must be finite")
         else ())
    | SigmoidKernel {gamma, coef0} =>
        ((case gamma of SOME g => checkPositiveFinite ("gamma", g) | NONE => ());
         if not (Real.isFinite coef0) then
           MlError.fail (MlError.InvalidConfig, "SigmoidKernel coef0 must be finite")
         else ())

  fun checkFiniteRealVec (label : string, rv : RealVector.vector) : unit =
    let
      val n = RealVector.length rv
      fun lp i =
        if i >= n then ()
        else
          let val v = RealVector.sub (rv, i)
          in
            if Real.isFinite v then lp (i + 1)
            else MlError.fail (MlError.NonFiniteInput, label ^ " contains non-finite value")
          end
    in
      lp 0
    end

  fun checkMatrixBytes (rows : int, cols : int, whereName : string) : unit =
    let
      val bytes = IntInf.* (IntInf.* (IntInf.fromInt rows, IntInf.fromInt cols), IntInf.fromInt 8)
    in
      if IntInf.> (bytes, #maxBytes MlError.defaultLimits) then
        MlError.fail (MlError.LimitExceeded,
          whereName ^ " matrix [" ^ Int.toString rows ^ ", " ^ Int.toString cols ^
          "] exceeds defaultLimits.maxBytes")
      else ()
    end

  fun checkPrecomputedSymmetry (xv : RealVector.vector, n : int) : unit =
    let
      fun lpI i =
        if i >= n then ()
        else
          let
            fun lpJ j =
              if j >= n then ()
              else
                let
                  val kij = RealVector.sub (xv, i * n + j)
                  val kji = RealVector.sub (xv, j * n + i)
                  val scale = 1.0 + Real.max (Real.abs kij, Real.abs kji)
                in
                  if Real.abs (kij - kji) > 1.0e~8 * scale then
                    MlError.fail (MlError.InvalidInput,
                      "PrecomputedKernel matrix must be symmetric")
                  else
                    lpJ (j + 1)
                end
          in
            lpJ (i + 1);
            lpI (i + 1)
          end
    in
      lpI 0
    end

  fun populationVariance (rv : RealVector.vector) : real =
    let
      val total = RealVector.length rv
    in
      if total <= 0 then 0.0
      else
        let
          fun welford (i, mean, m2) =
            if i >= total then m2 / Real.fromInt total
            else
              let
                val x = RealVector.sub (rv, i)
                val k = Real.fromInt (i + 1)
                val delta = x - mean
                val mean' = mean + delta / k
                val delta2 = x - mean'
              in
                welford (i + 1, mean', m2 + delta * delta2)
              end
        in
          welford (0, 0.0, 0.0)
        end
    end

  fun resolveGamma (nFeatures : int, rv : RealVector.vector) : real =
    let
      val v = populationVariance rv
      val denom = Real.fromInt nFeatures * v
    in
      if not (Real.isFinite denom) orelse denom <= 0.0 then
        1.0 / Real.fromInt (Int.max (1, nFeatures))
      else
        1.0 / denom
    end

  fun resolveKernel (k : kernel, nFeatures : int, rv : RealVector.vector) : kernel =
    case k of
      LinearKernel => LinearKernel
    | PrecomputedKernel => PrecomputedKernel
    | RbfKernel (SOME g) => RbfKernel (SOME g)
    | RbfKernel NONE => RbfKernel (SOME (resolveGamma (nFeatures, rv)))
    | PolyKernel {degree, gamma = SOME g, coef0} =>
        PolyKernel {degree = degree, gamma = SOME g, coef0 = coef0}
    | PolyKernel {degree, gamma = NONE, coef0} =>
        PolyKernel {degree = degree, gamma = SOME (resolveGamma (nFeatures, rv)), coef0 = coef0}
    | SigmoidKernel {gamma = SOME g, coef0} =>
        SigmoidKernel {gamma = SOME g, coef0 = coef0}
    | SigmoidKernel {gamma = NONE, coef0} =>
        SigmoidKernel {gamma = SOME (resolveGamma (nFeatures, rv)), coef0 = coef0}

  fun validateResolvedKernel (k : kernel) : unit =
    case k of
      LinearKernel => ()
    | PrecomputedKernel => ()
    | RbfKernel (SOME g) => checkPositiveFinite ("gamma", g)
    | RbfKernel NONE =>
        MlError.fail (MlError.InvalidInput, "resolved RbfKernel requires SOME gamma")
    | PolyKernel {degree, gamma = SOME g, coef0} =>
        (if degree < 1 then MlError.fail (MlError.InvalidInput, "degree must be >= 1") else ();
         checkPositiveFinite ("gamma", g);
         if not (Real.isFinite coef0) then
           MlError.fail (MlError.NonFiniteInput, "coef0 must be finite")
         else ())
    | PolyKernel {gamma = NONE, ...} =>
        MlError.fail (MlError.InvalidInput, "resolved PolyKernel requires SOME gamma")
    | SigmoidKernel {gamma = SOME g, coef0} =>
        (checkPositiveFinite ("gamma", g);
         if not (Real.isFinite coef0) then
           MlError.fail (MlError.NonFiniteInput, "coef0 must be finite")
         else ())
    | SigmoidKernel {gamma = NONE, ...} =>
        MlError.fail (MlError.InvalidInput, "resolved SigmoidKernel requires SOME gamma")

  fun intPow (base : real, exp : int) : real =
    let
      fun lp (b, e, acc) =
        if e <= 0 then acc
        else if e mod 2 = 1 then lp (b * b, e div 2, acc * b)
        else lp (b * b, e div 2, acc)
    in
      lp (base, exp, 1.0)
    end

  fun rowNormSqArr (rv : RealVector.vector, n : int, p : int) : RealVector.vector =
    RealVector.tabulate (n, fn i =>
      let
        val base = i * p
        fun lp (c, acc) =
          if c >= p then acc
          else
            let val v = RealVector.sub (rv, base + c)
            in lp (c + 1, acc + v * v) end
      in
        lp (0, 0.0)
      end)

  fun dotRows (a : RealVector.vector, aOff : int, b : RealVector.vector, bOff : int, p : int) : real =
    let
      fun lp (c, acc) =
        if c >= p then acc
        else lp (c + 1, acc + RealVector.sub (a, aOff + c) * RealVector.sub (b, bOff + c))
    in
      lp (0, 0.0)
    end

  fun sqDistRows (a : RealVector.vector, aOff : int, b : RealVector.vector, bOff : int, p : int) : real =
    let
      fun lp (c, acc) =
        if c >= p then acc
        else
          let val d = RealVector.sub (a, aOff + c) - RealVector.sub (b, bOff + c)
          in lp (c + 1, acc + d * d) end
    in
      lp (0, 0.0)
    end

  fun evalKernelPair (k : kernel, a : RealVector.vector, aOff : int,
                      b : RealVector.vector, bOff : int, p : int) : real =
    case k of
      LinearKernel => dotRows (a, aOff, b, bOff, p)
    | RbfKernel (SOME g) => Math.exp (~g * sqDistRows (a, aOff, b, bOff, p))
    | RbfKernel NONE => MlError.fail (MlError.InvalidInput, "unresolved RbfKernel")
    | PolyKernel {degree, gamma = SOME g, coef0} =>
        intPow (g * dotRows (a, aOff, b, bOff, p) + coef0, degree)
    | PolyKernel {gamma = NONE, ...} =>
        MlError.fail (MlError.InvalidInput, "unresolved PolyKernel")
    | SigmoidKernel {gamma = SOME g, coef0} =>
        Math.tanh (g * dotRows (a, aOff, b, bOff, p) + coef0)
    | SigmoidKernel {gamma = NONE, ...} =>
        MlError.fail (MlError.InvalidInput, "unresolved SigmoidKernel")
    | PrecomputedKernel =>
        MlError.fail (MlError.InvalidInput, "PrecomputedKernel requires Gram lookup")

  (* Batch kernel matrix evaluation K(X1 [m, p], X2 [n, p]) -> [m, n] using BLAS gemm *)
  fun computeKernelMatrix (k : kernel, x1 : Tensor.f64, x2 : Tensor.f64,
                           svIdxOpt : int vector option) : Tensor.f64 =
    let
      val (m, p1) =
        case Tensor.shape x1 of
          [r, c] => (r, c)
        | _ => MlError.fail (MlError.ShapeMismatch, "expected 2-D matrix")
      val (n, p2) =
        case Tensor.shape x2 of
          [r, c] => (r, c)
        | _ => MlError.fail (MlError.ShapeMismatch, "expected 2-D matrix")
    in
      case k of
        PrecomputedKernel =>
          let
            val svIdxs =
              case svIdxOpt of
                SOME v => v
              | NONE => MlError.fail (MlError.InvalidInput, "missing supportIdx for PrecomputedKernel")
            val x1v = Tensor.toRealVector (Tensor.contiguous x1)
            val ns = Vector.length svIdxs
            val () = checkMatrixBytes (m, ns, "computeKernelMatrix")
            val out = RealArray.array (m * ns, 0.0)
            fun fillR r =
              if r >= m then ()
              else
                let
                  val srcBase = r * p1
                  val dstBase = r * ns
                  fun fillS s =
                    if s >= ns then ()
                    else
                      let
                        val col = Vector.sub (svIdxs, s)
                        val () =
                          if col < 0 orelse col >= p1 then
                            MlError.fail (MlError.ShapeMismatch,
                              "PrecomputedKernel test column count mismatch")
                          else ()
                      in
                        RealArray.update (out, dstBase + s, RealVector.sub (x1v, srcBase + col));
                        fillS (s + 1)
                      end
                in
                  fillS 0;
                  fillR (r + 1)
                end
            val () = fillR 0
          in
            Tensor.fromRealVector ([m, ns], RealArray.vector out)
          end
      | LinearKernel =>
          let
            val () = if p1 <> p2 then MlError.fail (MlError.ShapeMismatch, "feature count mismatch") else ()
            val () = checkMatrixBytes (m, n, "computeKernelMatrix")
          in
            Blas.gemm {
              transA = Blas.NoTrans, transB = Blas.Trans,
              alpha = 1.0, a = Tensor.contiguous x1, b = Tensor.contiguous x2,
              beta = 0.0, c = NONE
            }
          end
      | RbfKernel (SOME g) =>
          let
            val () = if p1 <> p2 then MlError.fail (MlError.ShapeMismatch, "feature count mismatch") else ()
            val () = checkMatrixBytes (m, n, "computeKernelMatrix")
            val sqD = Tensor.cdist Tensor.DistSqEuclidean (x1, x2)
            val dv = Tensor.toRealVector (Tensor.contiguous sqD)
            val total = m * n
            val out = RealVector.tabulate (total, fn i => Math.exp (~g * RealVector.sub (dv, i)))
          in
            Tensor.fromRealVector ([m, n], out)
          end
      | PolyKernel {degree, gamma = SOME g, coef0} =>
          let
            val () = if p1 <> p2 then MlError.fail (MlError.ShapeMismatch, "feature count mismatch") else ()
            val () = checkMatrixBytes (m, n, "computeKernelMatrix")
            val gram = Blas.gemm {
              transA = Blas.NoTrans, transB = Blas.Trans,
              alpha = g, a = Tensor.contiguous x1, b = Tensor.contiguous x2,
              beta = 0.0, c = NONE
            }
            val gv = Tensor.toRealVector (Tensor.contiguous gram)
            val total = m * n
            val out = RealVector.tabulate (total, fn i => intPow (RealVector.sub (gv, i) + coef0, degree))
          in
            Tensor.fromRealVector ([m, n], out)
          end
      | SigmoidKernel {gamma = SOME g, coef0} =>
          let
            val () = if p1 <> p2 then MlError.fail (MlError.ShapeMismatch, "feature count mismatch") else ()
            val () = checkMatrixBytes (m, n, "computeKernelMatrix")
            val gram = Blas.gemm {
              transA = Blas.NoTrans, transB = Blas.Trans,
              alpha = g, a = Tensor.contiguous x1, b = Tensor.contiguous x2,
              beta = 0.0, c = NONE
            }
            val gv = Tensor.toRealVector (Tensor.contiguous gram)
            val total = m * n
            val out = RealVector.tabulate (total, fn i => Math.tanh (RealVector.sub (gv, i) + coef0))
          in
            Tensor.fromRealVector ([m, n], out)
          end
      | _ => MlError.fail (MlError.InvalidInput, "unresolved kernel parameter")
    end

  (* ---- LRU Kernel-Row Cache ---- *)

  type kernel_cache = {
    n : int,
    maxRows : int,
    used : int ref,
    head : int ref,
    tail : int ref,
    prev : int array,
    next : int array,
    inCache : bool array,
    rows : RealArray.array option array,
    fillRow : int -> RealArray.array
  }

  fun mkKernelCache (n : int, p : int, cacheSizeMb : real, k : kernel,
                     xv : RealVector.vector, preSubOpt : int vector option) : kernel_cache =
    let
      val bytesPerRow = Real.fromInt (Int.max (1, n)) * 8.0
      val maxBudget = Real.fromLargeInt (#maxBytes MlError.defaultLimits)
      val budgetBytes = Real.min (maxBudget, cacheSizeMb * 1024.0 * 1024.0)
      val capRaw =
        if budgetBytes <= 0.0 then 0
        else
          let val rowsFit = budgetBytes / bytesPerRow
          in if rowsFit >= Real.fromInt n then n else Real.floor rowsFit end
      val maxRows = Int.min (n, Int.max (0, capRaw))
      val xNormSq =
        case k of
          RbfKernel _ => rowNormSqArr (xv, n, p)
        | _ => RealVector.fromList []
      fun fillRow (i : int) : RealArray.array =
        let
          val arr = RealArray.array (n, 0.0)
        in
          case k of
            PrecomputedKernel =>
              let
                val subIdx = valOf preSubOpt
                val ri = Vector.sub (subIdx, i)
                val rowBase = ri * p
                fun lp j =
                  if j >= n then ()
                  else
                    (RealArray.update (arr, j, RealVector.sub (xv, rowBase + Vector.sub (subIdx, j)));
                     lp (j + 1))
              in
                lp 0; arr
              end
          | LinearKernel =>
              let
                val iOff = i * p
                fun lp j =
                  if j >= n then ()
                  else
                    (RealArray.update (arr, j, dotRows (xv, iOff, xv, j * p, p));
                     lp (j + 1))
              in
                lp 0; arr
              end
          | RbfKernel (SOME g) =>
              let
                val iOff = i * p
                val ni = RealVector.sub (xNormSq, i)
                fun lp j =
                  if j >= n then ()
                  else
                    let
                      val d2 =
                        if i = j then 0.0
                        else
                          let
                            val nj = RealVector.sub (xNormSq, j)
                            val dot = dotRows (xv, iOff, xv, j * p, p)
                            val raw = ni + nj - 2.0 * dot
                          in
                            if raw < 1.0e~8 * (ni + nj) orelse not (Real.isFinite raw) then
                              sqDistRows (xv, iOff, xv, j * p, p)
                            else
                              Real.max (0.0, raw)
                          end
                    in
                      RealArray.update (arr, j, Math.exp (~g * d2));
                      lp (j + 1)
                    end
              in
                lp 0; arr
              end
          | PolyKernel {degree, gamma = SOME g, coef0} =>
              let
                val iOff = i * p
                fun lp j =
                  if j >= n then ()
                  else
                    (RealArray.update (arr, j,
                       intPow (g * dotRows (xv, iOff, xv, j * p, p) + coef0, degree));
                     lp (j + 1))
              in
                lp 0; arr
              end
          | SigmoidKernel {gamma = SOME g, coef0} =>
              let
                val iOff = i * p
                fun lp j =
                  if j >= n then ()
                  else
                    (RealArray.update (arr, j,
                       Math.tanh (g * dotRows (xv, iOff, xv, j * p, p) + coef0));
                     lp (j + 1))
              in
                lp 0; arr
              end
          | _ => MlError.fail (MlError.InvalidInput, "unresolved kernel")
        end
    in
      {
        n = n,
        maxRows = maxRows,
        used = ref 0,
        head = ref (~1),
        tail = ref (~1),
        prev = Array.array (n, ~1),
        next = Array.array (n, ~1),
        inCache = Array.array (n, false),
        rows = Array.array (n, NONE),
        fillRow = fillRow
      }
    end

  fun cacheUnlink (c : kernel_cache, idx : int) : unit =
    let
      val pIdx = Array.sub (#prev c, idx)
      val nIdx = Array.sub (#next c, idx)
    in
      if pIdx <> ~1 then Array.update (#next c, pIdx, nIdx)
      else #head c := nIdx;
      if nIdx <> ~1 then Array.update (#prev c, nIdx, pIdx)
      else #tail c := pIdx;
      Array.update (#prev c, idx, ~1);
      Array.update (#next c, idx, ~1)
    end

  fun cacheInsertHead (c : kernel_cache, idx : int) : unit =
    let
      val h = !(#head c)
    in
      Array.update (#prev c, idx, ~1);
      Array.update (#next c, idx, h);
      if h <> ~1 then Array.update (#prev c, h, idx)
      else #tail c := idx;
      #head c := idx
    end

  fun getKernelRow (c : kernel_cache, i : int) : RealArray.array =
    if #maxRows c <= 0 then
      #fillRow c i
    else if Array.sub (#inCache c, i) then
      (if !(#head c) <> i then
         (cacheUnlink (c, i);
          cacheInsertHead (c, i))
       else ();
       valOf (Array.sub (#rows c, i)))
    else
      let
        val () =
          if !(#used c) >= #maxRows c then
            let
              val victim = !(#tail c)
            in
              if victim <> ~1 then
                (cacheUnlink (c, victim);
                 Array.update (#inCache c, victim, false);
                 Array.update (#rows c, victim, NONE);
                 #used c := !(#used c) - 1)
              else ()
            end
          else ()
        val row = #fillRow c i
      in
        Array.update (#rows c, i, SOME row);
        Array.update (#inCache c, i, true);
        cacheInsertHead (c, i);
        #used c := !(#used c) + 1;
        row
      end

  (* ---- LIBSVM SMO Solver (C-SVM & Nu-SVM, Fan-Chen-Lin 2005) ---- *)

  datatype bound_status = ST_LOWER | ST_UPPER | ST_FREE

  fun statusOf (a : real, cVal : real) : bound_status =
    if a <= 0.0 then ST_LOWER
    else if a >= cVal then ST_UPPER
    else ST_FREE

  fun smoSolve {
    nSamples : int,
    l : int,
    y : RealVector.vector,
    pVec : RealVector.vector,
    cVec : RealVector.vector,
    alphaInit : RealVector.vector,
    cache : kernel_cache,
    tol : real,
    maxIter : int,
    shrinking : bool,
    isNu : bool
  } : {alpha : RealVector.vector, rho : real, r : real, kktViolation : real} =
    let
      val alpha = RealArray.tabulate (l, fn i => RealVector.sub (alphaInit, i))
      val status = Array.tabulate (l, fn i =>
        statusOf (RealArray.sub (alpha, i), RealVector.sub (cVec, i)))
      val qd = RealArray.array (l, 0.0)
      val () =
        let
          fun lp s =
            if s >= nSamples then ()
            else
              let
                val row = getKernelRow (cache, s)
                val d = RealArray.sub (row, s)
              in
                RealArray.update (qd, s, d);
                if l = 2 * nSamples then RealArray.update (qd, s + nSamples, d) else ();
                lp (s + 1)
              end
        in
          lp 0
        end

      val g = RealArray.tabulate (l, fn i => RealVector.sub (pVec, i))
      val gBar = RealArray.array (l, 0.0)

      (* Initialize G and G_bar for non-zero alphaInit *)
      val () =
        let
          fun lp i =
            if i >= l then ()
            else
              let
                val ai = RealArray.sub (alpha, i)
                val ci = RealVector.sub (cVec, i)
              in
                if not (Real.== (ai, 0.0)) then
                  let
                    val row = getKernelRow (cache, i mod nSamples)
                    val yi = RealVector.sub (y, i)
                    val isUpper = Array.sub (status, i) = ST_UPPER
                    fun up k =
                      if k >= l then ()
                      else
                        let
                          val qik = yi * RealVector.sub (y, k) * RealArray.sub (row, k mod nSamples)
                        in
                          RealArray.update (g, k, RealArray.sub (g, k) + ai * qik);
                          if isUpper then
                            RealArray.update (gBar, k, RealArray.sub (gBar, k) + ci * qik)
                          else ();
                          up (k + 1)
                        end
                  in
                    up 0
                  end
                else ();
                lp (i + 1)
              end
        in
          lp 0
        end

      val activeSet = Array.tabulate (l, fn i => i)
      val isActive = Array.array (l, true)
      val activeSize = ref l
      val unshrinkDone = ref false

      fun updateStatus (i : int) : unit =
        let
          val ci = RealVector.sub (cVec, i)
          val ai = RealArray.sub (alpha, i)
          val st =
            if ai >= ci then (RealArray.update (alpha, i, ci); ST_UPPER)
            else if ai <= 0.0 then (RealArray.update (alpha, i, 0.0); ST_LOWER)
            else ST_FREE
        in
          Array.update (status, i, st)
        end

      fun isIUp (i : int) : bool =
        let
          val st = Array.sub (status, i)
          val yi = RealVector.sub (y, i)
        in
          (yi > 0.0 andalso st <> ST_UPPER) orelse (yi < 0.0 andalso st <> ST_LOWER)
        end

      fun isILow (i : int) : bool =
        let
          val st = Array.sub (status, i)
          val yi = RealVector.sub (y, i)
        in
          (yi > 0.0 andalso st <> ST_LOWER) orelse (yi < 0.0 andalso st <> ST_UPPER)
        end

      fun reconstructGradient () : unit =
        if !activeSize = l then ()
        else
          let
            val () =
              let
                fun lp k =
                  if k >= l then ()
                  else
                    (if not (Array.sub (isActive, k)) then
                       RealArray.update (g, k, RealArray.sub (gBar, k) + RealVector.sub (pVec, k))
                     else ();
                     lp (k + 1))
              in
                lp 0
              end
            val act = !activeSize
            fun lpFree a =
              if a >= act then ()
              else
                let
                  val j = Array.sub (activeSet, a)
                in
                  if Array.sub (status, j) = ST_FREE then
                    let
                      val rowJ = getKernelRow (cache, j mod nSamples)
                      val aj = RealArray.sub (alpha, j)
                      val yj = RealVector.sub (y, j)
                      val ayj = aj * yj
                      fun lpInactive k =
                        if k >= l then ()
                        else
                          (if not (Array.sub (isActive, k)) then
                             let
                               val qjk = ayj * RealVector.sub (y, k) * RealArray.sub (rowJ, k mod nSamples)
                             in
                               RealArray.update (g, k, RealArray.sub (g, k) + qjk)
                             end
                           else ();
                           lpInactive (k + 1))
                    in
                      lpInactive 0
                    end
                  else ();
                  lpFree (a + 1)
                end
          in
            lpFree 0
          end

      fun unshrink () : unit =
        if !activeSize = l then ()
        else
          let
            val () = reconstructGradient ()
            fun reset a =
              if a >= l then ()
              else
                (Array.update (activeSet, a, a);
                 Array.update (isActive, a, true);
                 reset (a + 1))
          in
            reset 0;
            activeSize := l
          end

      fun shrinkVar (aIdx : int) : unit =
        let
          val lastIdx = !activeSize - 1
          val i = Array.sub (activeSet, aIdx)
          val j = Array.sub (activeSet, lastIdx)
        in
          Array.update (activeSet, aIdx, j);
          Array.update (activeSet, lastIdx, i);
          Array.update (isActive, i, false);
          activeSize := lastIdx
        end

      fun selectWssC () : (int * int * real) option =
        let
          val act = !activeSize
          fun findMax (a, gmax1, has1, iMax, gmax2, has2) =
            if a >= act then (gmax1, has1, iMax, gmax2, has2)
            else
              let
                val t = Array.sub (activeSet, a)
                val yt = RealVector.sub (y, t)
                val gt = RealArray.sub (g, t)
                val st = Array.sub (status, t)
                val (gmax1', has1', iMax') =
                  if (yt > 0.0 andalso st <> ST_UPPER) orelse (yt < 0.0 andalso st <> ST_LOWER) then
                    let val v = ~yt * gt
                    in if not has1 orelse v >= gmax1 then (v, true, t) else (gmax1, has1, iMax) end
                  else (gmax1, has1, iMax)
                val (gmax2', has2') =
                  if (yt > 0.0 andalso st <> ST_LOWER) orelse (yt < 0.0 andalso st <> ST_UPPER) then
                    let val v = yt * gt
                    in if not has2 orelse v >= gmax2 then (v, true) else (gmax2, has2) end
                  else (gmax2, has2)
              in
                findMax (a + 1, gmax1', has1', iMax', gmax2', has2')
              end
          val (gmax1, has1, i, gmax2, has2) = findMax (0, 0.0, false, ~1, 0.0, false)
          val viol = if has1 andalso has2 then gmax1 + gmax2 else 0.0
        in
          if not has1 orelse not has2 orelse viol < tol then
            NONE
          else
            let
              val rowI = getKernelRow (cache, i mod nSamples)
              val qdi = RealArray.sub (qd, i)
              fun findJ (a, bestJ, objMin) =
                if a >= act then bestJ
                else
                  let
                    val j = Array.sub (activeSet, a)
                  in
                    if isILow j then
                      let
                        val gradDiff = gmax1 + RealVector.sub (y, j) * RealArray.sub (g, j)
                      in
                        if gradDiff > 0.0 then
                          let
                            val rawQuad = qdi + RealArray.sub (qd, j)
                                          - 2.0 * RealArray.sub (rowI, j mod nSamples)
                            val quadCoef = if rawQuad > 0.0 then rawQuad else tauEps
                            val objDiff = ~(gradDiff * gradDiff) / quadCoef
                          in
                            if objDiff <= objMin then findJ (a + 1, j, objDiff)
                            else findJ (a + 1, bestJ, objMin)
                          end
                        else findJ (a + 1, bestJ, objMin)
                      end
                    else findJ (a + 1, bestJ, objMin)
                  end
              val j = findJ (0, ~1, Real.posInf)
            in
              if j = ~1 then NONE else SOME (i, j, viol)
            end
        end

      fun selectWssNu () : (int * int * real) option =
        let
          val act = !activeSize
          fun findMax (a, gmp, hasP1, ip, gmp2, hasP2, gmn, hasN1, in_, gmn2, hasN2) =
            if a >= act then (gmp, hasP1, ip, gmp2, hasP2, gmn, hasN1, in_, gmn2, hasN2)
            else
              let
                val t = Array.sub (activeSet, a)
                val yt = RealVector.sub (y, t)
                val gt = RealArray.sub (g, t)
                val st = Array.sub (status, t)
              in
                if yt > 0.0 then
                  let
                    val (gmp', hasP1', ip') =
                      if st <> ST_UPPER then
                        let val v = ~gt
                        in if not hasP1 orelse v >= gmp then (v, true, t) else (gmp, hasP1, ip) end
                      else (gmp, hasP1, ip)
                    val (gmp2', hasP2') =
                      if st <> ST_LOWER then
                        let val v = gt
                        in if not hasP2 orelse v >= gmp2 then (v, true) else (gmp2, hasP2) end
                      else (gmp2, hasP2)
                  in
                    findMax (a + 1, gmp', hasP1', ip', gmp2', hasP2', gmn, hasN1, in_, gmn2, hasN2)
                  end
                else
                  let
                    val (gmn', hasN1', in_') =
                      if st <> ST_LOWER then
                        let val v = gt
                        in if not hasN1 orelse v >= gmn then (v, true, t) else (gmn, hasN1, in_) end
                      else (gmn, hasN1, in_)
                    val (gmn2', hasN2') =
                      if st <> ST_UPPER then
                        let val v = ~gt
                        in if not hasN2 orelse v >= gmn2 then (v, true) else (gmn2, hasN2) end
                      else (gmn2, hasN2)
                  in
                    findMax (a + 1, gmp, hasP1, ip, gmp2, hasP2, gmn', hasN1', in_', gmn2', hasN2')
                  end
              end
          val (gmp, hasP1, ip, gmp2, hasP2, gmn, hasN1, in_, gmn2, hasN2) =
            findMax (0, 0.0, false, ~1, 0.0, false, 0.0, false, ~1, 0.0, false)
          val vp = if hasP1 andalso hasP2 then gmp + gmp2 else 0.0
          val vn = if hasN1 andalso hasN2 then gmn + gmn2 else 0.0
          val viol = Real.max (vp, vn)
        in
          if viol < tol then NONE
          else
            let
              val rowP = if ip <> ~1 then SOME (getKernelRow (cache, ip mod nSamples)) else NONE
              val rowN = if in_ <> ~1 then SOME (getKernelRow (cache, in_ mod nSamples)) else NONE
              fun findJ (a, bestI, bestJ, objMin) =
                if a >= act then (bestI, bestJ)
                else
                  let
                    val j = Array.sub (activeSet, a)
                    val yj = RealVector.sub (y, j)
                    val st = Array.sub (status, j)
                  in
                    if yj > 0.0 then
                      if st <> ST_LOWER andalso ip <> ~1 then
                        let
                          val gradDiff = gmp + RealArray.sub (g, j)
                        in
                          if gradDiff > 0.0 then
                            let
                              val rP = valOf rowP
                              val rawQ = RealArray.sub (qd, ip) + RealArray.sub (qd, j)
                                         - 2.0 * RealArray.sub (rP, j mod nSamples)
                              val q = if rawQ > 0.0 then rawQ else tauEps
                              val obj = ~(gradDiff * gradDiff) / q
                            in
                              if obj <= objMin then findJ (a + 1, ip, j, obj)
                              else findJ (a + 1, bestI, bestJ, objMin)
                            end
                          else findJ (a + 1, bestI, bestJ, objMin)
                        end
                      else findJ (a + 1, bestI, bestJ, objMin)
                    else
                      if st <> ST_UPPER andalso in_ <> ~1 then
                        let
                          val gradDiff = gmn - RealArray.sub (g, j)
                        in
                          if gradDiff > 0.0 then
                            let
                              val rN = valOf rowN
                              val rawQ = RealArray.sub (qd, in_) + RealArray.sub (qd, j)
                                         - 2.0 * RealArray.sub (rN, j mod nSamples)
                              val q = if rawQ > 0.0 then rawQ else tauEps
                              val obj = ~(gradDiff * gradDiff) / q
                            in
                              if obj <= objMin then findJ (a + 1, in_, j, obj)
                              else findJ (a + 1, bestI, bestJ, objMin)
                            end
                          else findJ (a + 1, bestI, bestJ, objMin)
                        end
                      else findJ (a + 1, bestI, bestJ, objMin)
                  end
              val (bi, bj) = findJ (0, ~1, ~1, Real.posInf)
            in
              if bi = ~1 orelse bj = ~1 then NONE else SOME (bi, bj, viol)
            end
        end

      fun doShrinkingC () : unit =
        let
          val act = !activeSize
          fun scanMax (a, gm1, h1, gm2, h2) =
            if a >= act then (gm1, h1, gm2, h2)
            else
              let
                val t = Array.sub (activeSet, a)
                val yt = RealVector.sub (y, t)
                val gt = RealArray.sub (g, t)
                val st = Array.sub (status, t)
                val (gm1', h1') =
                  if (yt > 0.0 andalso st <> ST_UPPER) orelse (yt < 0.0 andalso st <> ST_LOWER) then
                    let val v = ~yt * gt in if not h1 orelse v > gm1 then (v, true) else (gm1, h1) end
                  else (gm1, h1)
                val (gm2', h2') =
                  if (yt > 0.0 andalso st <> ST_LOWER) orelse (yt < 0.0 andalso st <> ST_UPPER) then
                    let val v = yt * gt in if not h2 orelse v > gm2 then (v, true) else (gm2, h2) end
                  else (gm2, h2)
              in
                scanMax (a + 1, gm1', h1', gm2', h2')
              end
          val (gm1, h1, gm2, h2) = scanMax (0, 0.0, false, 0.0, false)
        in
          if not h1 orelse not h2 then ()
          else
            let
              val () =
                if not (!unshrinkDone) andalso gm1 + gm2 <= tol * 10.0 then
                  (unshrinkDone := true;
                   unshrink ())
                else ()
              fun beShrunk (k : int) : bool =
                let
                  val st = Array.sub (status, k)
                  val yk = RealVector.sub (y, k)
                  val gk = RealArray.sub (g, k)
                in
                  if st = ST_UPPER then
                    if yk > 0.0 then ~gk > gm1 else ~gk > gm2
                  else if st = ST_LOWER then
                    if yk > 0.0 then gk > gm2 else gk > gm1
                  else false
                end
              fun loopShrink a =
                if a >= !activeSize then ()
                else
                  let val k = Array.sub (activeSet, a)
                  in
                    if beShrunk k then shrinkVar a
                    else loopShrink (a + 1)
                  end
            in
              loopShrink 0
            end
        end

      fun doShrinkingNu () : unit =
        let
          val act = !activeSize
          fun scanMax (a, gmp, hp1, gmp2, hp2, gmn, hn1, gmn2, hn2) =
            if a >= act then (gmp, hp1, gmp2, hp2, gmn, hn1, gmn2, hn2)
            else
              let
                val t = Array.sub (activeSet, a)
                val yt = RealVector.sub (y, t)
                val gt = RealArray.sub (g, t)
                val st = Array.sub (status, t)
              in
                if yt > 0.0 then
                  let
                    val (gmp', hp1') =
                      if st <> ST_UPPER then
                        let val v = ~gt in if not hp1 orelse v > gmp then (v, true) else (gmp, hp1) end
                      else (gmp, hp1)
                    val (gmp2', hp2') =
                      if st <> ST_LOWER then
                        let val v = gt in if not hp2 orelse v > gmp2 then (v, true) else (gmp2, hp2) end
                      else (gmp2, hp2)
                  in
                    scanMax (a + 1, gmp', hp1', gmp2', hp2', gmn, hn1, gmn2, hn2)
                  end
                else
                  let
                    val (gmn', hn1') =
                      if st <> ST_LOWER then
                        let val v = gt in if not hn1 orelse v > gmn then (v, true) else (gmn, hn1) end
                      else (gmn, hn1)
                    val (gmn2', hn2') =
                      if st <> ST_UPPER then
                        let val v = ~gt in if not hn2 orelse v > gmn2 then (v, true) else (gmn2, hn2) end
                      else (gmn2, hn2)
                  in
                    scanMax (a + 1, gmp, hp1, gmp2, hp2, gmn', hn1', gmn2', hn2')
                  end
              end
          val (gmp, hp1, gmp2, hp2, gmn, hn1, gmn2, hn2) =
            scanMax (0, 0.0, false, 0.0, false, 0.0, false, 0.0, false)
          val m1 = Real.max (if hp1 andalso hp2 then gmp + gmp2 else 0.0,
                             if hn1 andalso hn2 then gmn + gmn2 else 0.0)
          val () =
            if not (!unshrinkDone) andalso m1 <= tol * 10.0 then
              (unshrinkDone := true;
               unshrink ())
            else ()
          fun beShrunk (k : int) : bool =
            let
              val st = Array.sub (status, k)
              val yk = RealVector.sub (y, k)
              val gk = RealArray.sub (g, k)
            in
              if yk > 0.0 then
                if not hp1 orelse not hp2 then false
                else if st = ST_UPPER then ~gk > gmp
                else if st = ST_LOWER then gk > gmp2
                else false
              else
                if not hn1 orelse not hn2 then false
                else if st = ST_UPPER then ~gk > gmn2
                else if st = ST_LOWER then gk > gmn
                else false
            end
          fun loopShrink a =
            if a >= !activeSize then ()
            else
              let val k = Array.sub (activeSet, a)
              in
                if beShrunk k then shrinkVar a
                else loopShrink (a + 1)
              end
        in
          loopShrink 0
        end

      val shrinkPeriod = Int.min (l, 1000) + 1
      val counter = ref shrinkPeriod

      fun updatePair (i : int, j : int) : unit =
        let
          val rowI = getKernelRow (cache, i mod nSamples)
          val rowJ = getKernelRow (cache, j mod nSamples)
          val ci = RealVector.sub (cVec, i)
          val cj = RealVector.sub (cVec, j)
          val yi = RealVector.sub (y, i)
          val yj = RealVector.sub (y, j)
          val oldAi = RealArray.sub (alpha, i)
          val oldAj = RealArray.sub (alpha, j)
          val kij = RealArray.sub (rowI, j mod nSamples)
          val rawQuad = RealArray.sub (qd, i) + RealArray.sub (qd, j) - 2.0 * kij
          val quadCoef = if rawQuad > 0.0 then rawQuad else tauEps
          val (newAi, newAj) =
            if yi * yj < 0.0 then
              let
                val delta = (~(RealArray.sub (g, i)) - RealArray.sub (g, j)) / quadCoef
                val diff = oldAi - oldAj
                val ai0 = oldAi + delta
                val aj0 = oldAj + delta
                val (ai1, aj1) =
                  if diff > 0.0 then
                    if aj0 < 0.0 then (diff, 0.0) else (ai0, aj0)
                  else
                    if ai0 < 0.0 then (0.0, ~diff) else (ai0, aj0)
              in
                if diff > ci - cj then
                  if ai1 > ci then (ci, ci - diff) else (ai1, aj1)
                else
                  if aj1 > cj then (cj + diff, cj) else (ai1, aj1)
              end
            else
              let
                val delta = (RealArray.sub (g, i) - RealArray.sub (g, j)) / quadCoef
                val sum = oldAi + oldAj
                val ai0 = oldAi - delta
                val aj0 = oldAj + delta
                val (ai1, aj1) =
                  if sum > ci then
                    if ai0 > ci then (ci, sum - ci) else (ai0, aj0)
                  else
                    if aj0 < 0.0 then (sum, 0.0) else (ai0, aj0)
              in
                if sum > cj then
                  if aj1 > cj then (sum - cj, cj) else (ai1, aj1)
                else
                  if ai1 < 0.0 then (0.0, sum) else (ai1, aj1)
              end
          val oldUi = Array.sub (status, i) = ST_UPPER
          val oldUj = Array.sub (status, j) = ST_UPPER
          val () = RealArray.update (alpha, i, newAi)
          val () = RealArray.update (alpha, j, newAj)
          val () = updateStatus i
          val () = updateStatus j
          val newUi = Array.sub (status, i) = ST_UPPER
          val newUj = Array.sub (status, j) = ST_UPPER
          val dAi = RealArray.sub (alpha, i) - oldAi
          val dAj = RealArray.sub (alpha, j) - oldAj
          val dyi = dAi * yi
          val dyj = dAj * yj
          val act = !activeSize
          fun updateActiveG a =
            if a >= act then ()
            else
              let
                val k = Array.sub (activeSet, a)
                val yk = RealVector.sub (y, k)
                val qik = dyi * yk * RealArray.sub (rowI, k mod nSamples)
                val qjk = dyj * yk * RealArray.sub (rowJ, k mod nSamples)
              in
                RealArray.update (g, k, RealArray.sub (g, k) + qik + qjk);
                updateActiveG (a + 1)
              end
          val () = updateActiveG 0
          fun addGBar (idx, row, sign) =
            let
              val cVal = RealVector.sub (cVec, idx)
              val yIdx = RealVector.sub (y, idx)
              val factor = sign * cVal * yIdx
              fun lp k =
                if k >= l then ()
                else
                  let val q = factor * RealVector.sub (y, k) * RealArray.sub (row, k mod nSamples)
                  in
                    RealArray.update (gBar, k, RealArray.sub (gBar, k) + q);
                    lp (k + 1)
                  end
            in
              lp 0
            end
        in
          if oldUi <> newUi then
            addGBar (i, rowI, if newUi then 1.0 else ~1.0)
          else ();
          if oldUj <> newUj then
            addGBar (j, rowJ, if newUj then 1.0 else ~1.0)
          else ()
        end

      fun mainLoop (iter : int) : unit =
        if iter >= maxIter then ()
        else
          let
            val () =
              if shrinking then
                (counter := !counter - 1;
                 if !counter <= 0 then
                   (counter := shrinkPeriod;
                    if isNu then doShrinkingNu () else doShrinkingC ())
                 else ())
              else ()
            val selOpt = if isNu then selectWssNu () else selectWssC ()
          in
            case selOpt of
              SOME (i, j, _) =>
                (updatePair (i, j);
                 mainLoop (iter + 1))
            | NONE =>
                if !activeSize < l then
                  (unshrink ();
                   let
                     val selFull = if isNu then selectWssNu () else selectWssC ()
                   in
                     case selFull of
                       SOME (i, j, _) =>
                         (counter := shrinkPeriod;
                          updatePair (i, j);
                          mainLoop (iter + 1))
                     | NONE => ()
                   end)
                else ()
          end

      val () = mainLoop 0
      val () = unshrink ()

      (* Compute final rho, r, and exact full-set KKT violation *)
      val (rho, r, kktViol) =
        if not isNu then
          let
            fun scan (k, sumFree, nFree, gm1, h1, gm2, h2) =
              if k >= l then (sumFree, nFree, gm1, h1, gm2, h2)
              else
                let
                  val yk = RealVector.sub (y, k)
                  val gk = RealArray.sub (g, k)
                  val st = Array.sub (status, k)
                  val yg = yk * gk
                  val (sf', nf') =
                    if st = ST_FREE then (sumFree + yg, nFree + 1) else (sumFree, nFree)
                  val (gm1', h1') =
                    if (yk > 0.0 andalso st <> ST_UPPER) orelse (yk < 0.0 andalso st <> ST_LOWER) then
                      let val v = ~yg in if not h1 orelse v > gm1 then (v, true) else (gm1, h1) end
                    else (gm1, h1)
                  val (gm2', h2') =
                    if (yk > 0.0 andalso st <> ST_LOWER) orelse (yk < 0.0 andalso st <> ST_UPPER) then
                      let val v = yg in if not h2 orelse v > gm2 then (v, true) else (gm2, h2) end
                    else (gm2, h2)
                in
                  scan (k + 1, sf', nf', gm1', h1', gm2', h2')
                end
            val (sf, nf, gm1, h1, gm2, h2) = scan (0, 0.0, 0, 0.0, false, 0.0, false)
            val rhoVal =
              if nf > 0 then sf / Real.fromInt nf
              else if h1 andalso h2 then (gm2 - gm1) / 2.0
              else if h2 then gm2
              else if h1 then ~gm1
              else 0.0
            val viol =
              if h1 andalso h2 then Real.max (0.0, gm1 + gm2)
              else 0.0
          in
            (rhoVal, 1.0, viol)
          end
        else
          let
            fun scan (k, sfp, nfp, sfn, nfn, gmp, hp1, gmp2, hp2, gmn, hn1, gmn2, hn2) =
              if k >= l then (sfp, nfp, sfn, nfn, gmp, hp1, gmp2, hp2, gmn, hn1, gmn2, hn2)
              else
                let
                  val yk = RealVector.sub (y, k)
                  val gk = RealArray.sub (g, k)
                  val st = Array.sub (status, k)
                in
                  if yk > 0.0 then
                    let
                      val (sfp', nfp') = if st = ST_FREE then (sfp + gk, nfp + 1) else (sfp, nfp)
                      val (gmp', hp1') =
                        if st <> ST_UPPER then
                          let val v = ~gk in if not hp1 orelse v > gmp then (v, true) else (gmp, hp1) end
                        else (gmp, hp1)
                      val (gmp2', hp2') =
                        if st <> ST_LOWER then
                          let val v = gk in if not hp2 orelse v > gmp2 then (v, true) else (gmp2, hp2) end
                        else (gmp2, hp2)
                    in
                      scan (k + 1, sfp', nfp', sfn, nfn, gmp', hp1', gmp2', hp2', gmn, hn1, gmn2, hn2)
                    end
                  else
                    let
                      val (sfn', nfn') = if st = ST_FREE then (sfn - gk, nfn + 1) else (sfn, nfn)
                      val (gmn', hn1') =
                        if st <> ST_LOWER then
                          let val v = gk in if not hn1 orelse v > gmn then (v, true) else (gmn, hn1) end
                        else (gmn, hn1)
                      val (gmn2', hn2') =
                        if st <> ST_UPPER then
                          let val v = ~gk in if not hn2 orelse v > gmn2 then (v, true) else (gmn2, hn2) end
                        else (gmn2, hn2)
                    in
                      scan (k + 1, sfp, nfp, sfn', nfn', gmp, hp1, gmp2, hp2, gmn', hn1', gmn2', hn2')
                    end
                end
            val (sfp, nfp, sfn, nfn, gmp, hp1, gmp2, hp2, gmn, hn1, gmn2, hn2) =
              scan (0, 0.0, 0, 0.0, 0, 0.0, false, 0.0, false, 0.0, false, 0.0, false)
            (* r1 = avg_free(+)(G_i) = rho + r, r2 = avg_free(-)(-G_i) = rho - r *)
            val r1 =
              if nfp > 0 then sfp / Real.fromInt nfp
              else if hp1 andalso hp2 then (gmp2 - gmp) / 2.0
              else if hp2 then gmp2
              else if hp1 then ~gmp
              else 0.0
            val r2 =
              if nfn > 0 then sfn / Real.fromInt nfn
              else if hn1 andalso hn2 then (gmn2 - gmn) / 2.0
              else if hn2 then gmn2
              else if hn1 then ~gmn
              else 0.0
            val rhoVal = (r1 + r2) / 2.0
            val rVal = (r1 - r2) / 2.0
            val violP = if hp1 andalso hp2 then Real.max (0.0, gmp + gmp2) else 0.0
            val violN = if hn1 andalso hn2 then Real.max (0.0, gmn + gmn2) else 0.0
          in
            (rhoVal, rVal, Real.max (violP, violN))
          end
    in
      {alpha = RealArray.vector alpha, rho = rho, r = r, kktViolation = kktViol}
    end

  (* ---- Platt Sigmoid Calibration & Wu-Lin-Weng Multiclass Coupling ---- *)

  fun sigmoidPredict (dec : real, a : real, b : real) : real =
    let
      val fApB = dec * a + b
    in
      if fApB >= 0.0 then
        let val e = Math.exp (~fApB) in e / (1.0 + e) end
      else
        1.0 / (1.0 + Math.exp fApB)
    end

  fun fitPlattParams (decValues : real vector, labels01 : int vector) : real * real =
    let
      val m = Vector.length decValues
      val (nPos, nNeg) =
        let
          fun count (i, np, nn) =
            if i >= m then (np, nn)
            else if Vector.sub (labels01, i) > 0 then count (i + 1, np + 1, nn)
            else count (i + 1, np, nn + 1)
        in
          count (0, 0, 0)
        end
    in
      if nPos = 0 then (0.0, 20.0)
      else if nNeg = 0 then (0.0, ~20.0)
      else
        let
          val hiTarget = Real.fromInt (nPos + 1) / Real.fromInt (nPos + 2)
          val loTarget = 1.0 / Real.fromInt (nNeg + 2)
          val t = RealVector.tabulate (m, fn i =>
            if Vector.sub (labels01, i) > 0 then hiTarget else loTarget)
          val maxIter = 100
          val minStep = 1.0e~10
          val sigma = 1.0e~12
          val eps = 1.0e~5
          val bInit = Math.ln (Real.fromInt (nNeg + 1) / Real.fromInt (nPos + 1))

          fun evalObj (a : real, b : real) : real =
            let
              fun lp (i, acc) =
                if i >= m then acc
                else
                  let
                    val fApB = Vector.sub (decValues, i) * a + b
                    val ti = RealVector.sub (t, i)
                    val term =
                      if fApB >= 0.0 then
                        ti * fApB + Math.ln (1.0 + Math.exp (~fApB))
                      else
                        (ti - 1.0) * fApB + Math.ln (1.0 + Math.exp fApB)
                  in
                    lp (i + 1, acc + term)
                  end
            in
              lp (0, 0.0)
            end

          fun loop (iter : int, a : real, b : real, fval : real) : real * real =
            if iter >= maxIter then (a, b)
            else
              let
                fun accum (i, h11, h22, h21, g1, g2) =
                  if i >= m then (h11, h22, h21, g1, g2)
                  else
                    let
                      val fi = Vector.sub (decValues, i)
                      val fApB = fi * a + b
                      val (p, q) =
                        if fApB >= 0.0 then
                          let val e = Math.exp (~fApB)
                          in (e / (1.0 + e), 1.0 / (1.0 + e)) end
                        else
                          let val e = Math.exp fApB
                          in (1.0 / (1.0 + e), e / (1.0 + e)) end
                      val d2 = p * q
                      val d1 = RealVector.sub (t, i) - p
                    in
                      accum (i + 1,
                             h11 + fi * fi * d2,
                             h22 + d2,
                             h21 + fi * d2,
                             g1 + fi * d1,
                             g2 + d1)
                    end
                val (h11Base, h22Base, h21, g1, g2) = accum (0, sigma, sigma, 0.0, 0.0, 0.0)
              in
                if Real.abs g1 < eps andalso Real.abs g2 < eps then (a, b)
                else
                  let
                    fun findDampedDir (damp : real) : (real * real * real) option =
                      if damp > 1.0e6 then NONE
                      else
                        let
                          val h11 = h11Base + damp
                          val h22 = h22Base + damp
                          val det = h11 * h22 - h21 * h21
                        in
                          if not (Real.isFinite det) orelse det <= 1.0e~30 then
                            findDampedDir (if damp <= 0.0 then 1.0e~12 else damp * 10.0)
                          else
                            let
                              val dA = ~(h22 * g1 - h21 * g2) / det
                              val dB = ~(~h21 * g1 + h11 * g2) / det
                              val gd = g1 * dA + g2 * dB
                            in
                              if Real.isFinite gd andalso gd < 0.0 then SOME (dA, dB, gd)
                              else findDampedDir (if damp <= 0.0 then 1.0e~12 else damp * 10.0)
                            end
                        end
                  in
                    case findDampedDir 0.0 of
                      NONE => (a, b)
                    | SOME (dA, dB, gd) =>
                        let
                          fun ls stepSize =
                            if stepSize < minStep then (a, b, fval, false)
                            else
                              let
                                val newA = a + stepSize * dA
                                val newB = b + stepSize * dB
                                val newf = evalObj (newA, newB)
                              in
                                if Real.isFinite newf andalso newf <= fval + 0.0001 * stepSize * gd then
                                  (newA, newB, newf, true)
                                else
                                  ls (stepSize / 2.0)
                              end
                          val (na, nb, nf, ok) = ls 1.0
                        in
                          if ok then loop (iter + 1, na, nb, nf)
                          else (a, b)
                        end
                  end
              end
        in
          loop (0, 0.0, bInit, evalObj (0.0, bInit))
        end
    end

  fun multiclassProbability (k : int, r : RealArray.array) : RealVector.vector =
    let
      val maxIter = Int.max (100, k)
      val eps = 0.005 / Real.fromInt k
      val p = RealArray.array (k, 1.0 / Real.fromInt k)
      val q = RealArray.array (k * k, 0.0)
      val () =
        let
          fun initT t =
            if t >= k then ()
            else
              let
                fun initJ (j, diagAcc) =
                  if j >= k then RealArray.update (q, t * k + t, diagAcc)
                  else if j < t then
                    let
                      val rjt = RealArray.sub (r, j * k + t)
                      val qtj = ~rjt * RealArray.sub (r, t * k + j)
                    in
                      RealArray.update (q, t * k + j, qtj);
                      RealArray.update (q, j * k + t, qtj);
                      initJ (j + 1, diagAcc + rjt * rjt)
                    end
                  else if j > t then
                    let val rjt = RealArray.sub (r, j * k + t)
                    in initJ (j + 1, diagAcc + rjt * rjt) end
                  else
                    initJ (j + 1, diagAcc)
              in
                initJ (0, 0.0);
                initT (t + 1)
              end
        in
          initT 0
        end
      val qp = RealArray.array (k, 0.0)
      fun iterLoop iter =
        if iter >= maxIter then ()
        else
          let
            fun compQP (t, pQpAcc) =
              if t >= k then pQpAcc
              else
                let
                  fun inner (j, s) =
                    if j >= k then s
                    else inner (j + 1, s + RealArray.sub (q, t * k + j) * RealArray.sub (p, j))
                  val qpt = inner (0, 0.0)
                in
                  RealArray.update (qp, t, qpt);
                  compQP (t + 1, pQpAcc + RealArray.sub (p, t) * qpt)
                end
            val pQp = compQP (0, 0.0)
            fun maxDiff (t, md) =
              if t >= k then md
              else
                let val d = Real.abs (RealArray.sub (qp, t) - pQp)
                in maxDiff (t + 1, if d > md then d else md) end
          in
            if maxDiff (0, 0.0) < eps then ()
            else
              let
                fun updateT (t, curPQp) =
                  if t >= k then ()
                  else
                    let
                      val qtt = RealArray.sub (q, t * k + t)
                      val diff = (~(RealArray.sub (qp, t)) + curPQp) / qtt
                      val pt = RealArray.sub (p, t)
                      val () = RealArray.update (p, t, pt + diff)
                      val nextPQp = (curPQp + diff * (diff * qtt + 2.0 * RealArray.sub (qp, t)))
                                    / ((1.0 + diff) * (1.0 + diff))
                      fun renorm j =
                        if j >= k then ()
                        else
                          (RealArray.update (qp, j,
                             (RealArray.sub (qp, j) + diff * RealArray.sub (q, t * k + j)) / (1.0 + diff));
                           RealArray.update (p, j, RealArray.sub (p, j) / (1.0 + diff));
                           renorm (j + 1))
                    in
                      renorm 0;
                      updateT (t + 1, nextPQp)
                    end
              in
                updateT (0, pQp);
                iterLoop (iter + 1)
              end
          end
      val () = iterLoop 0
      val () =
        let
          fun clampNonNeg t =
            if t >= k then ()
            else
              (if RealArray.sub (p, t) < 0.0 then RealArray.update (p, t, 0.0) else ();
               clampNonNeg (t + 1))
        in clampNonNeg 0 end
      val s =
        let
          fun lp (t, acc) = if t >= k then acc else lp (t + 1, acc + RealArray.sub (p, t))
        in lp (0, 0.0) end
    in
      if not (Real.isFinite s) orelse s <= 0.0 then
        RealVector.tabulate (k, fn _ => 1.0 / Real.fromInt k)
      else
        RealVector.tabulate (k, fn t => RealArray.sub (p, t) / s)
    end

  (* ---- Core Svc / NuSvc Fitting & Evaluation ---- *)

  fun bsearchI64 (v : Int64.int vector, x : Int64.int) : int =
    let
      fun go (lo, hi) =
        let val mid = lo + (hi - lo) div 2
        in
          case Int64.compare (x, Vector.sub (v, mid)) of
            EQUAL => mid
          | LESS => go (lo, mid - 1)
          | GREATER => go (mid + 1, hi)
        end
    in
      go (0, Vector.length v - 1)
    end

  fun fitSvcCore {c : real, nuOpt : real option, kernel : kernel, tol : real,
                  maxIter : int, shrinking : bool, cacheSizeMb : real,
                  probability : bool, seed : Word64.word}
                 (x : Tensor.f64, y : Tensor.i64) : svc_model =
    let
      val () = checkPositiveFinite ("c", c)
      val () = (case nuOpt of SOME nu => checkNu nu | NONE => ())
      val () = checkKernelSpec kernel
      val () = checkPositiveFinite ("tol", tol)
      val () = checkMaxIter maxIter
      val () = checkNonNegFinite ("cacheSizeMb", cacheSizeMb)

      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        case kernel of
          PrecomputedKernel =>
            if n <> p then
              MlError.fail (MlError.ShapeMismatch,
                "PrecomputedKernel requires square [n, n] training matrix")
            else ()
        | _ => ()
      val xCont = Tensor.contiguous x
      val xv = Tensor.toRealVector xCont
      val () =
        case kernel of
          PrecomputedKernel => checkPrecomputedSymmetry (xv, n)
        | _ => ()
      val rKernel = resolveKernel (kernel, p, xv)

      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val () =
        if k < 2 then
          MlError.fail (MlError.InvalidLabel, "SVC requires at least 2 distinct classes")
        else ()

      val cv = Tensor.toVector classes
      val yv = Tensor.toVector y
      val classBuckets = Array.array (k, [] : int list)
      val () =
        let
          fun lp i =
            if i >= n then ()
            else
              let val ci = bsearchI64 (cv, Vector.sub (yv, i))
              in
                Array.update (classBuckets, ci, i :: Array.sub (classBuckets, ci));
                lp (i + 1)
              end
        in
          lp 0
        end
      val classIdxs = Vector.tabulate (k, fn ci => Vector.fromList (List.rev (Array.sub (classBuckets, ci))))
      val nPairs = (k * (k - 1)) div 2

      (* Solve binary problem for two class index vectors *)
      fun solvePair (idxPos : int vector, idxNeg : int vector,
                     posFirstInPair : bool) =
        let
          val np = Vector.length idxPos
          val nn = Vector.length idxNeg
          val m = np + nn
          val subIdx = Vector.tabulate (m, fn t =>
            if t < np then Vector.sub (idxPos, t) else Vector.sub (idxNeg, t - np))
          val xSubVec =
            case rKernel of
              PrecomputedKernel => xv
            | _ =>
                let
                  val arr = RealArray.array (m * p, 0.0)
                  fun cp r =
                    if r >= m then RealArray.vector arr
                    else
                      let
                        val srcBase = Vector.sub (subIdx, r) * p
                        val dstBase = r * p
                        fun cc j =
                          if j >= p then ()
                          else (RealArray.update (arr, dstBase + j, RealVector.sub (xv, srcBase + j)); cc (j + 1))
                      in
                        cc 0; cp (r + 1)
                      end
                in
                  cp 0
                end
          val yBin = RealVector.tabulate (m, fn t =>
            if t < np then (if posFirstInPair then 1.0 else ~1.0)
            else (if posFirstInPair then ~1.0 else 1.0))
          val cache =
            mkKernelCache (m, p, cacheSizeMb, rKernel, xSubVec,
              case rKernel of PrecomputedKernel => SOME subIdx | _ => NONE)
          val res =
            case nuOpt of
              NONE =>
                let
                  val pVec = RealVector.tabulate (m, fn _ => ~1.0)
                  val cVec = RealVector.tabulate (m, fn _ => c)
                  val aInit = RealVector.tabulate (m, fn _ => 0.0)
                in
                  smoSolve {
                    nSamples = m, l = m, y = yBin, pVec = pVec, cVec = cVec,
                    alphaInit = aInit, cache = cache, tol = tol, maxIter = maxIter,
                    shrinking = shrinking, isNu = false
                  }
                end
            | SOME nu =>
                let
                  val halfSum = nu * Real.fromInt m / 2.0
                  val () =
                    if halfSum > Real.fromInt (Int.min (np, nn)) + 1.0e~12 then
                      MlError.fail (MlError.InvalidConfig, "specified nu is infeasible for class counts")
                    else ()
                  val sumPos = ref halfSum
                  val sumNeg = ref halfSum
                  val aInit = RealVector.tabulate (m, fn t =>
                    let
                      val rem = if RealVector.sub (yBin, t) > 0.0 then sumPos else sumNeg
                      val v = Real.min (1.0, !rem)
                    in
                      rem := Real.max (0.0, !rem - v);
                      v
                    end)
                  val pVec = RealVector.tabulate (m, fn _ => 0.0)
                  val cVec = RealVector.tabulate (m, fn _ => 1.0)
                  val raw = smoSolve {
                    nSamples = m, l = m, y = yBin, pVec = pVec, cVec = cVec,
                    alphaInit = aInit, cache = cache, tol = tol, maxIter = maxIter,
                    shrinking = shrinking, isNu = true
                  }
                in
                  if #r raw > 1.0e~15 then
                    {
                      alpha = RealVector.map (fn a => a / #r raw) (#alpha raw),
                      rho = #rho raw / #r raw,
                      r = #r raw,
                      kktViolation = #kktViolation raw
                    }
                  else raw
                end
          val coef = RealVector.tabulate (m, fn t =>
            RealVector.sub (yBin, t) * RealVector.sub (#alpha res, t))
        in
          {
            coefPos = RealVector.tabulate (np, fn t => RealVector.sub (coef, t)),
            coefNeg = RealVector.tabulate (nn, fn t => RealVector.sub (coef, np + t)),
            intercept = ~(#rho res),
            kktViolation = #kktViolation res
          }
        end

      (* For k = 2: train with classes[1] as +1 and classes[0] as -1 so decision > 0 predicts classes[1].
         For k >= 3: train each pair (i, j) with i < j with classes[i] as +1 and classes[j] as -1. *)
      val pairCoefs = Array.array (nPairs, {pIdx = 0, nIdx = 0, cPos = RealVector.fromList [],
                                            cNeg = RealVector.fromList [], intercept = 0.0, viol = 0.0})
      val () =
        if k = 2 then
          let
            val r = solvePair (Vector.sub (classIdxs, 0), Vector.sub (classIdxs, 1), false)
          in
            Array.update (pairCoefs, 0, {
              pIdx = 0, nIdx = 1,
              cPos = #coefPos r, cNeg = #coefNeg r,
              intercept = #intercept r, viol = #kktViolation r
            })
          end
        else
          let
            val pCounter = ref 0
            fun lpI i =
              if i >= k then ()
              else
                let
                  fun lpJ j =
                    if j >= k then ()
                    else
                      let
                        val r = solvePair (Vector.sub (classIdxs, i), Vector.sub (classIdxs, j), true)
                      in
                        Array.update (pairCoefs, !pCounter, {
                          pIdx = i, nIdx = j,
                          cPos = #coefPos r, cNeg = #coefNeg r,
                          intercept = #intercept r, viol = #kktViolation r
                        });
                        pCounter := !pCounter + 1;
                        lpJ (j + 1)
                      end
                in
                  lpJ (i + 1);
                  lpI (i + 1)
                end
          in
            lpI 0
          end

      (* Mark non-zero SVs per class *)
      val isSvPerClass = Vector.tabulate (k, fn ci =>
        Array.array (Vector.length (Vector.sub (classIdxs, ci)), false))
      val maxViol = ref 0.0
      val () =
        let
          fun markPair pi =
            if pi >= nPairs then ()
            else
              let
                val {pIdx, nIdx, cPos, cNeg, viol, ...} = Array.sub (pairCoefs, pi)
                val mp = Vector.sub (isSvPerClass, pIdx)
                val mn = Vector.sub (isSvPerClass, nIdx)
                fun lpPos t =
                  if t >= RealVector.length cPos then ()
                  else (if Real.abs (RealVector.sub (cPos, t)) > 0.0 then Array.update (mp, t, true) else ();
                        lpPos (t + 1))
                fun lpNeg t =
                  if t >= RealVector.length cNeg then ()
                  else (if Real.abs (RealVector.sub (cNeg, t)) > 0.0 then Array.update (mn, t, true) else ();
                        lpNeg (t + 1))
              in
                if viol > !maxViol then maxViol := viol else ();
                lpPos 0;
                lpNeg 0;
                markPair (pi + 1)
              end
        in
          markPair 0
        end

      (* Collect SV global indices and per-class compressed indices *)
      val nSupportArr = Array.array (k, 0)
      val svStartArr = Array.array (k, 0)
      val svOrigIdxRev = ref ([] : int list)
      val svLocalInClass = Vector.tabulate (k, fn ci =>
        let
          val mask = Vector.sub (isSvPerClass, ci)
          val idxs = Vector.sub (classIdxs, ci)
          val len = Vector.length idxs
          val start = List.length (!svOrigIdxRev)
          val () = Array.update (svStartArr, ci, start)
          val mapArr = Array.array (len, ~1)
          fun lp (t, cnt) =
            if t >= len then cnt
            else if Array.sub (mask, t) then
              (Array.update (mapArr, t, start + cnt);
               svOrigIdxRev := Vector.sub (idxs, t) :: !svOrigIdxRev;
               lp (t + 1, cnt + 1))
            else
              lp (t + 1, cnt)
          val cnt = lp (0, 0)
        in
          Array.update (nSupportArr, ci, cnt);
          mapArr
        end)
      val totalSV = List.length (!svOrigIdxRev)
      val () =
        if totalSV > #maxSupportVectors MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "support vector count exceeds limit")
        else ()
      val supportIdxTensor =
        Tensor.fromList TensorDtype.i64 ([totalSV], List.map Int64.fromInt (List.rev (!svOrigIdxRev)))
      val supportVectorsTensor =
        if totalSV = 0 then Tensor.zeros TensorDtype.f64 [0, p]
        else MlMatrix.takeRows (xCont, supportIdxTensor)

      (* Build dualCoef [k - 1, totalSV] and intercept [nPairs] *)
      val dualArr = RealArray.array ((k - 1) * totalSV, 0.0)
      val intVec = RealVector.tabulate (nPairs, fn pi => #intercept (Array.sub (pairCoefs, pi)))
      val () =
        let
          fun fillPair pi =
            if pi >= nPairs then ()
            else
              let
                val {pIdx, nIdx, cPos, cNeg, ...} = Array.sub (pairCoefs, pi)
                val mapP = Vector.sub (svLocalInClass, pIdx)
                val mapN = Vector.sub (svLocalInClass, nIdx)
                val rowForPos = if k = 2 then 0 else nIdx - 1
                val rowForNeg = if k = 2 then 0 else pIdx
                fun lpP t =
                  if t >= RealVector.length cPos then ()
                  else
                    let val svPos = Array.sub (mapP, t)
                    in
                      if svPos >= 0 then
                        RealArray.update (dualArr, rowForPos * totalSV + svPos, RealVector.sub (cPos, t))
                      else ();
                      lpP (t + 1)
                    end
                fun lpN t =
                  if t >= RealVector.length cNeg then ()
                  else
                    let val svPos = Array.sub (mapN, t)
                    in
                      if svPos >= 0 then
                        RealArray.update (dualArr, rowForNeg * totalSV + svPos, RealVector.sub (cNeg, t))
                      else ();
                      lpN (t + 1)
                    end
              in
                lpP 0;
                lpN 0;
                fillPair (pi + 1)
              end
        in
          fillPair 0
        end

      val dualCoefTensor = Tensor.fromRealVector ([k - 1, totalSV], RealArray.vector dualArr)
      val interceptTensor = Tensor.fromRealVector ([nPairs], intVec)
      val nSupportTensor = Tensor.fromVector TensorDtype.i64 ([k],
        Vector.tabulate (k, fn ci => Int64.fromInt (Array.sub (nSupportArr, ci))))

      (* Optional 5-fold CV Platt scaling when probability = true *)
      val (probAOpt, probBOpt) =
        if not probability then (NONE, NONE)
        else
          let
            val pA = RealArray.array (nPairs, 0.0)
            val pB = RealArray.array (nPairs, 0.0)
            val () =
              let
                val pairIdx = ref 0
                fun lpI i =
                  if i >= k then ()
                  else
                    let
                      val ci = Vector.sub (cv, i)
                      fun lpJ j =
                        if j >= k then ()
                        else
                          let
                            val cj = Vector.sub (cv, j)
                            val pi = !pairIdx
                            val () = pairIdx := pi + 1
                            (* Extract subset of samples belonging to classes ci and cj *)
                            val subRev = ref ([] : int list)
                            val ySubRev = ref ([] : Int64.int list)
                            val () =
                              let
                                fun scan r =
                                  if r >= n then ()
                                  else
                                    let val yr = Vector.sub (yv, r)
                                    in
                                      if yr = ci then
                                        (subRev := r :: !subRev;
                                         ySubRev := (if k = 2 then Int64.fromInt 0 else Int64.fromInt 1) :: !ySubRev)
                                      else if yr = cj then
                                        (subRev := r :: !subRev;
                                         ySubRev := (if k = 2 then Int64.fromInt 1 else Int64.fromInt 0) :: !ySubRev)
                                      else ();
                                      scan (r + 1)
                                    end
                              in
                                scan 0
                              end
                            val subList = List.rev (!subRev)
                            val mSub = List.length subList
                            val ySub01 = Vector.fromList (List.map Int64.toInt (List.rev (!ySubRev)))
                            val np = Vector.length (Vector.sub (classIdxs, i))
                            val nn = Vector.length (Vector.sub (classIdxs, j))
                            val minCnt = Int.min (np, nn)
                            val nFolds = Int.min (5, minCnt)
                            val isPrecomputed = case rKernel of PrecomputedKernel => true | _ => false
                            val decVals =
                              if nFolds >= 2 andalso not isPrecomputed then
                                let
                                  val subT = Tensor.fromList TensorDtype.i64 ([mSub], List.map Int64.fromInt subList)
                                  val xSub = MlMatrix.takeRows (xCont, subT)
                                  val ySubT = Tensor.fromList TensorDtype.i64 ([mSub], List.rev (!ySubRev))
                                  val folds = MlSplit.stratifiedKFold {
                                    y = ySubT, nSplits = nFolds, shuffle = true, seed = seed
                                  }
                                  val oofDec = RealArray.array (mSub, 0.0)
                                  val () =
                                    Vector.app (fn {train, test} =>
                                      let
                                        val xTr = MlMatrix.takeRows (xSub, train)
                                        val yTr = MlMatrix.takeLabels (ySubT, train)
                                        val xTe = MlMatrix.takeRows (xSub, test)
                                        val foldModel = fitSvcCore {
                                          c = c, nuOpt = nuOpt, kernel = rKernel, tol = tol,
                                          maxIter = maxIter, shrinking = shrinking,
                                          cacheSizeMb = cacheSizeMb, probability = false, seed = seed
                                        } (xTr, yTr)
                                        val decTe = Tensor.toRealVector (Tensor.contiguous
                                          (evalBinaryOrPairRaw foldModel xTe))
                                        val teIdx = Tensor.toVector test
                                        fun copyTe u =
                                          if u >= Vector.length teIdx then ()
                                          else
                                            (RealArray.update (oofDec, Int64.toInt (Vector.sub (teIdx, u)),
                                               RealVector.sub (decTe, u));
                                             copyTe (u + 1))
                                      in
                                        copyTe 0
                                      end) folds
                                in
                                  Vector.tabulate (mSub, fn u => RealArray.sub (oofDec, u))
                                end
                              else
                                (* Fallback when class count < 2 or precomputed *)
                                let
                                  val subT = Tensor.fromList TensorDtype.i64 ([mSub], List.map Int64.fromInt subList)
                                  val xSub = MlMatrix.takeRows (xCont, subT)
                                  val kMat = computeKernelMatrix (rKernel, xSub, supportVectorsTensor,
                                    SOME (Vector.tabulate (totalSV, fn s => Int64.toInt (Vector.sub (Tensor.toVector supportIdxTensor, s)))))
                                  val kv = Tensor.toRealVector (Tensor.contiguous kMat)
                                  val dualV = Tensor.toRealVector (Tensor.contiguous dualCoefTensor)
                                  val bVal = RealVector.sub (intVec, pi)
                                  val sI = Array.sub (svStartArr, i)
                                  val cI = Array.sub (nSupportArr, i)
                                  val sJ = Array.sub (svStartArr, j)
                                  val cJ = Array.sub (nSupportArr, j)
                                in
                                  Vector.tabulate (mSub, fn r =>
                                    let
                                      val kOff = r * totalSV
                                      fun sumRange (st, cnt, rowCoef, acc) =
                                        let
                                          val rowOff = rowCoef * totalSV
                                          fun lp (u, a) =
                                            if u >= cnt then a
                                            else
                                              let val idx = st + u
                                              in lp (u + 1, a + RealVector.sub (dualV, rowOff + idx) * RealVector.sub (kv, kOff + idx)) end
                                        in
                                          lp (0, acc)
                                        end
                                      val s1 = sumRange (sI, cI, if k = 2 then 0 else j - 1, bVal)
                                      val s2 = sumRange (sJ, cJ, if k = 2 then 0 else i, s1)
                                    in
                                      s2
                                    end)
                                end
                            val (pa, pb) = fitPlattParams (decVals, ySub01)
                          in
                            RealArray.update (pA, pi, pa);
                            RealArray.update (pB, pi, pb);
                            lpJ (j + 1)
                          end
                    in
                      lpJ (i + 1);
                      lpI (i + 1)
                    end
              in
                lpI 0
              end
          in
            (SOME (Tensor.fromRealVector ([nPairs], RealArray.vector pA)),
             SOME (Tensor.fromRealVector ([nPairs], RealArray.vector pB)))
          end
    in
      {
        classes = classes,
        nSupport = nSupportTensor,
        supportIdx = supportIdxTensor,
        supportVectors = supportVectorsTensor,
        dualCoef = dualCoefTensor,
        intercept = interceptTensor,
        kernel = rKernel,
        nTrainFeatures = p,
        probA = probAOpt,
        probB = probBOpt,
        kktViolation = !maxViol
      }
    end

  and evalBinaryOrPairRaw (m : svc_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (nSamples, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        if p <> #nTrainFeatures m then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString (#nTrainFeatures m) ^ " features, got " ^ Int.toString p)
        else ()
      val totalSV = Tensor.size (#supportIdx m)
      val b0 = RealVector.sub (Tensor.toRealVector (Tensor.contiguous (#intercept m)), 0)
    in
      if totalSV = 0 then
        Tensor.full TensorDtype.f64 ([nSamples], b0)
      else
        let
          val svIdxs = Vector.map Int64.toInt (Tensor.toVector (#supportIdx m))
          val kMat = computeKernelMatrix (#kernel m, x, #supportVectors m, SOME svIdxs)
          val kv = Tensor.toRealVector (Tensor.contiguous kMat)
          val dv = Tensor.toRealVector (Tensor.contiguous (#dualCoef m))
          val out = RealVector.tabulate (nSamples, fn r =>
            let
              val kOff = r * totalSV
              fun lp (s, acc) =
                if s >= totalSV then acc
                else lp (s + 1, acc + RealVector.sub (dv, s) * RealVector.sub (kv, kOff + s))
            in
              lp (0, b0)
            end)
        in
          Tensor.fromRealVector ([nSamples], out)
        end
    end

  fun evalAllPairsSvc (m : svc_model, x : Tensor.f64) : int * int * RealArray.array =
    let
      val (nSamples, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        if p <> #nTrainFeatures m then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString (#nTrainFeatures m) ^ " features, got " ^ Int.toString p)
        else ()
      val k = Tensor.size (#classes m)
      val nPairs = (k * (k - 1)) div 2
      val totalSV = Tensor.size (#supportIdx m)
      val nSup = Vector.map Int64.toInt (Tensor.toVector (#nSupport m))
      val svStart = Array.array (k, 0)
      val () =
        let
          fun lp (c, acc) =
            if c >= k then ()
            else (Array.update (svStart, c, acc); lp (c + 1, acc + Vector.sub (nSup, c)))
        in
          lp (0, 0)
        end
      val intV = Tensor.toRealVector (Tensor.contiguous (#intercept m))
      val out = RealArray.array (nSamples * nPairs, 0.0)
    in
      if totalSV = 0 then
        let
          fun lp r =
            if r >= nSamples then ()
            else
              let
                fun cp pi =
                  if pi >= nPairs then ()
                  else (RealArray.update (out, r * nPairs + pi, RealVector.sub (intV, pi)); cp (pi + 1))
              in
                cp 0; lp (r + 1)
              end
          val () = lp 0
        in
          (nSamples, nPairs, out)
        end
      else
        let
          val svIdxs = Vector.map Int64.toInt (Tensor.toVector (#supportIdx m))
          val kMat = computeKernelMatrix (#kernel m, x, #supportVectors m, SOME svIdxs)
          val kv = Tensor.toRealVector (Tensor.contiguous kMat)
          val dv = Tensor.toRealVector (Tensor.contiguous (#dualCoef m))
          fun evalSample r =
            if r >= nSamples then ()
            else
              let
                val kOff = r * totalSV
                val outOff = r * nPairs
                val pairIdx = ref 0
                fun lpI i =
                  if i >= k then ()
                  else
                    let
                      val sI = Array.sub (svStart, i)
                      val cI = Vector.sub (nSup, i)
                      fun lpJ j =
                        if j >= k then ()
                        else
                          let
                            val pi = !pairIdx
                            val () = pairIdx := pi + 1
                            val sJ = Array.sub (svStart, j)
                            val cJ = Vector.sub (nSup, j)
                            val rowForI = if k = 2 then 0 else j - 1
                            val rowForJ = if k = 2 then 0 else i
                            fun sumRange (st, cnt, rowCoef, acc) =
                              let
                                val rowOff = rowCoef * totalSV
                                fun lp (u, a) =
                                  if u >= cnt then a
                                  else
                                    let val idx = st + u
                                    in lp (u + 1, a + RealVector.sub (dv, rowOff + idx) * RealVector.sub (kv, kOff + idx)) end
                              in
                                lp (0, acc)
                              end
                            val v0 = RealVector.sub (intV, pi)
                            val v1 = sumRange (sI, cI, rowForI, v0)
                            val v2 = sumRange (sJ, cJ, rowForJ, v1)
                          in
                            RealArray.update (out, outOff + pi, v2);
                            lpJ (j + 1)
                          end
                    in
                      lpJ (i + 1);
                      lpI (i + 1)
                    end
              in
                lpI 0;
                evalSample (r + 1)
              end
          val () = evalSample 0
        in
          (nSamples, nPairs, out)
        end
    end

  fun fitSvc (cfg : svc_config) (x : Tensor.f64, y : Tensor.i64) : svc_model =
    fitSvcCore {
      c = #c cfg, nuOpt = NONE, kernel = #kernel cfg, tol = #tol cfg,
      maxIter = #maxIter cfg, shrinking = #shrinking cfg,
      cacheSizeMb = #cacheSizeMb cfg, probability = #probability cfg,
      seed = #seed cfg
    } (x, y)

  fun decisionFunctionSvc (m : svc_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val k = Tensor.size (#classes m)
    in
      if k = 2 then
        evalBinaryOrPairRaw m x
      else
        let
          val (nSamples, nPairs, pairScores) = evalAllPairsSvc (m, x)
          val votes = RealArray.array (nSamples * k, 0.0)
          val confs = RealArray.array (nSamples * k, 0.0)
          fun lpR r =
            if r >= nSamples then ()
            else
              let
                val pOff = r * nPairs
                val kOff = r * k
                val piRef = ref 0
                fun lpI i =
                  if i >= k then ()
                  else
                    let
                      fun lpJ j =
                        if j >= k then ()
                        else
                          let
                            val pi = !piRef
                            val () = piRef := pi + 1
                            val s = RealArray.sub (pairScores, pOff + pi)
                          in
                            if s > 0.0 then
                              RealArray.update (votes, kOff + i, RealArray.sub (votes, kOff + i) + 1.0)
                            else
                              RealArray.update (votes, kOff + j, RealArray.sub (votes, kOff + j) + 1.0);
                            RealArray.update (confs, kOff + i, RealArray.sub (confs, kOff + i) + s);
                            RealArray.update (confs, kOff + j, RealArray.sub (confs, kOff + j) - s);
                            lpJ (j + 1)
                          end
                    in
                      lpJ (i + 1);
                      lpI (i + 1)
                    end
              in
                lpI 0;
                lpR (r + 1)
              end
          val () = lpR 0
          val out = RealVector.tabulate (nSamples * k, fn idx =>
            let
              val v = RealArray.sub (votes, idx)
              val c = RealArray.sub (confs, idx)
            in
              v + c / (3.0 * (Real.abs c + 1.0))
            end)
        in
          Tensor.fromRealVector ([nSamples, k], out)
        end
    end

  fun predictSvc (m : svc_model) (x : Tensor.f64) : Tensor.i64 =
    let
      val k = Tensor.size (#classes m)
      val cv = Tensor.toVector (#classes m)
    in
      if k = 2 then
        let
          val dec = evalBinaryOrPairRaw m x
          val dv = Tensor.toRealVector (Tensor.contiguous dec)
          val n = RealVector.length dv
          val c0 = Vector.sub (cv, 0)
          val c1 = Vector.sub (cv, 1)
        in
          Tensor.fromVector TensorDtype.i64 ([n],
            Vector.tabulate (n, fn i => if RealVector.sub (dv, i) > 0.0 then c1 else c0))
        end
      else
        let
          val (nSamples, nPairs, pairScores) = evalAllPairsSvc (m, x)
          val votes = Array.array (k, 0)
          val preds = Vector.tabulate (nSamples, fn r =>
            let
              fun zero c = if c >= k then () else (Array.update (votes, c, 0); zero (c + 1))
              val () = zero 0
              val pOff = r * nPairs
              val piRef = ref 0
              fun lpI i =
                if i >= k then ()
                else
                  let
                    fun lpJ j =
                      if j >= k then ()
                      else
                        let
                          val pi = !piRef
                          val () = piRef := pi + 1
                          val s = RealArray.sub (pairScores, pOff + pi)
                          val winner = if s > 0.0 then i else j
                        in
                          Array.update (votes, winner, Array.sub (votes, winner) + 1);
                          lpJ (j + 1)
                        end
                  in
                    lpJ (i + 1);
                    lpI (i + 1)
                  end
              val () = lpI 0
              fun best (c, bc, bv) =
                if c >= k then Vector.sub (cv, bc)
                else
                  let val v = Array.sub (votes, c)
                  in if v > bv then best (c + 1, c, v) else best (c + 1, bc, bv) end
            in
              best (1, 0, Array.sub (votes, 0))
            end)
        in
          Tensor.fromVector TensorDtype.i64 ([nSamples], preds)
        end
    end

  fun predictProbaSvc (m : svc_model) (x : Tensor.f64) : Tensor.f64 =
    case (#probA m, #probB m) of
      (SOME paT, SOME pbT) =>
        let
          val k = Tensor.size (#classes m)
          val paV = Tensor.toRealVector (Tensor.contiguous paT)
          val pbV = Tensor.toRealVector (Tensor.contiguous pbT)
        in
          if k = 2 then
            let
              val dec = evalBinaryOrPairRaw m x
              val dv = Tensor.toRealVector (Tensor.contiguous dec)
              val n = RealVector.length dv
              val a0 = RealVector.sub (paV, 0)
              val b0 = RealVector.sub (pbV, 0)
              val out = RealArray.array (n * 2, 0.0)
              fun lp i =
                if i >= n then ()
                else
                  let
                    val p1 = Real.min (1.0 - 1.0e~7, Real.max (1.0e~7,
                      sigmoidPredict (RealVector.sub (dv, i), a0, b0)))
                  in
                    RealArray.update (out, 2 * i, 1.0 - p1);
                    RealArray.update (out, 2 * i + 1, p1);
                    lp (i + 1)
                  end
              val () = lp 0
            in
              Tensor.fromRealVector ([n, 2], RealArray.vector out)
            end
          else
            let
              val (nSamples, nPairs, pairScores) = evalAllPairsSvc (m, x)
              val out = RealArray.array (nSamples * k, 0.0)
              val pairwiseProb = RealArray.array (k * k, 0.0)
              val minProb = 1.0e~7
              fun lpR r =
                if r >= nSamples then ()
                else
                  let
                    val pOff = r * nPairs
                    val piRef = ref 0
                    fun lpI i =
                      if i >= k then ()
                      else
                        let
                          fun lpJ j =
                            if j >= k then ()
                            else
                              let
                                val pi = !piRef
                                val () = piRef := pi + 1
                                val p = sigmoidPredict (
                                  RealArray.sub (pairScores, pOff + pi),
                                  RealVector.sub (paV, pi),
                                  RealVector.sub (pbV, pi))
                                val pc = Real.min (1.0 - minProb, Real.max (minProb, p))
                              in
                                RealArray.update (pairwiseProb, i * k + j, pc);
                                RealArray.update (pairwiseProb, j * k + i, 1.0 - pc);
                                lpJ (j + 1)
                              end
                        in
                          lpJ (i + 1);
                          lpI (i + 1)
                        end
                    val () = lpI 0
                    val probs = multiclassProbability (k, pairwiseProb)
                    val outOff = r * k
                    fun copyC c =
                      if c >= k then ()
                      else (RealArray.update (out, outOff + c, RealVector.sub (probs, c)); copyC (c + 1))
                  in
                    copyC 0;
                    lpR (r + 1)
                  end
              val () = lpR 0
            in
              Tensor.fromRealVector ([nSamples, k], RealArray.vector out)
            end
        end
    | _ =>
        MlError.fail (MlError.UnsupportedOperation,
          "predictProbaSvc requires fitting with probability = true")

  fun svcSupportVectors (m : svc_model) = {
    supportIdx = #supportIdx m,
    supportVectors = #supportVectors m,
    dualCoef = #dualCoef m,
    intercept = #intercept m,
    classes = #classes m,
    nSupport = #nSupport m,
    kernel = #kernel m,
    probA = #probA m,
    probB = #probB m
  }

  fun fromSvcSpec {supportIdx, supportVectors, dualCoef, intercept, classes,
                   nSupport, kernel, probA, probB} : svc_model =
    let
      val () = validateResolvedKernel kernel
      val lim = MlError.defaultLimits
      val k =
        case Tensor.shape classes of
          [c] => c
        | s => MlError.fail (MlError.ShapeMismatch,
                 "classes must be 1-D, got rank " ^ Int.toString (List.length s))
      val () =
        if k < 2 then MlError.fail (MlError.InvalidLabel, "fromSvcSpec requires >= 2 classes")
        else if k > #maxClasses lim then
          MlError.fail (MlError.LimitExceeded, "classes exceeds maxClasses")
        else ()
      val _ = MlMatrix.validateLabels (k, classes)
      val cv = Tensor.toVector classes
      val () =
        let
          fun chkSorted i =
            if i >= k - 1 then ()
            else if Vector.sub (cv, i) >= Vector.sub (cv, i + 1) then
              MlError.fail (MlError.InvalidLabel, "classes must be strictly ascending")
            else chkSorted (i + 1)
        in
          chkSorted 0
        end
      val nPairs = (k * (k - 1)) div 2
      val () =
        case Tensor.shape nSupport of
          [c] => if c <> k then MlError.fail (MlError.ShapeMismatch, "nSupport length mismatch") else ()
        | _ => MlError.fail (MlError.ShapeMismatch, "nSupport must be 1-D")
      val nSupVec = Tensor.toVector nSupport
      val sumSup = Vector.foldl (fn (v, acc) =>
        let
          val iv = Int64.toInt v handle Overflow => MlError.fail (MlError.LimitExceeded, "nSupport overflow")
        in
          if iv < 0 then MlError.fail (MlError.InvalidInput, "nSupport cannot be negative")
          else if acc + iv > #maxSupportVectors lim then
            MlError.fail (MlError.LimitExceeded, "total support vectors exceeds limit")
          else acc + iv
        end) 0 nSupVec
      val totalSV =
        case Tensor.shape supportIdx of
          [sv] =>
            if sv <> sumSup then
              MlError.fail (MlError.ShapeMismatch, "supportIdx length must equal sum(nSupport)")
            else sv
        | _ => MlError.fail (MlError.ShapeMismatch, "supportIdx must be 1-D")
      val (svRows, nFeat) =
        case Tensor.shape supportVectors of
          [r, c] => (r, c)
        | _ => MlError.fail (MlError.ShapeMismatch, "supportVectors must be 2-D")
      val () =
        if svRows <> totalSV then
          MlError.fail (MlError.ShapeMismatch, "supportVectors rows must match totalSV")
        else if nFeat <= 0 then
          MlError.fail (MlError.EmptyData, "supportVectors must have >= 1 feature")
        else if nFeat > #maxFeatures lim then
          MlError.fail (MlError.LimitExceeded, "nFeatures exceeds maxFeatures")
        else ()
      val svCont = Tensor.contiguous supportVectors
      val () = checkFiniteRealVec ("supportVectors", Tensor.toRealVector svCont)

      val sIdxVec = Tensor.toVector supportIdx
      val isPrecomp = case kernel of PrecomputedKernel => true | _ => false
      val () = Vector.app (fn v =>
        let
          val iv = Int64.toInt v handle Overflow => MlError.fail (MlError.InvalidInput, "supportIdx overflow")
        in
          if iv < 0 then MlError.fail (MlError.InvalidInput, "supportIdx must be non-negative")
          else if isPrecomp andalso iv >= nFeat then
            MlError.fail (MlError.InvalidInput, "PrecomputedKernel supportIdx out of bounds")
          else ()
        end) sIdxVec

      val () =
        case Tensor.shape dualCoef of
          [r, c] =>
            if r <> k - 1 orelse c <> totalSV then
              MlError.fail (MlError.ShapeMismatch,
                "dualCoef must have shape [nClasses - 1, totalSV]")
            else ()
        | _ => MlError.fail (MlError.ShapeMismatch, "dualCoef must be 2-D")
      val dcCont = Tensor.contiguous dualCoef
      val () = checkFiniteRealVec ("dualCoef", Tensor.toRealVector dcCont)

      val () =
        case Tensor.shape intercept of
          [p] => if p <> nPairs then MlError.fail (MlError.ShapeMismatch, "intercept length mismatch") else ()
        | _ => MlError.fail (MlError.ShapeMismatch, "intercept must be 1-D")
      val intCont = Tensor.contiguous intercept
      val () = checkFiniteRealVec ("intercept", Tensor.toRealVector intCont)

      val (pAOpt, pBOpt) =
        case (probA, probB) of
          (NONE, NONE) => (NONE, NONE)
        | (SOME pa, SOME pb) =>
            (case (Tensor.shape pa, Tensor.shape pb) of
               ([l1], [l2]) =>
                 if l1 <> nPairs orelse l2 <> nPairs then
                   MlError.fail (MlError.ShapeMismatch, "probA/probB length mismatch")
                 else
                   let
                     val pac = Tensor.contiguous pa
                     val pbc = Tensor.contiguous pb
                   in
                     checkFiniteRealVec ("probA", Tensor.toRealVector pac);
                     checkFiniteRealVec ("probB", Tensor.toRealVector pbc);
                     (SOME pac, SOME pbc)
                   end
             | _ => MlError.fail (MlError.ShapeMismatch, "probA/probB must be 1-D"))
        | _ => MlError.fail (MlError.InvalidInput, "probA and probB must both be SOME or NONE")
    in
      {
        classes = Tensor.contiguous classes,
        nSupport = Tensor.contiguous nSupport,
        supportIdx = Tensor.contiguous supportIdx,
        supportVectors = svCont,
        dualCoef = dcCont,
        intercept = intCont,
        kernel = kernel,
        nTrainFeatures = nFeat,
        probA = pAOpt,
        probB = pBOpt,
        kktViolation = 0.0
      }
    end

  fun svcKktViolation (m : svc_model) : real = #kktViolation m

  fun fitNuSvc {nu, kernel, tol, maxIter, shrinking, cacheSizeMb} (x, y) : nu_svc_model =
    {
      svc = fitSvcCore {
        c = 1.0, nuOpt = SOME nu, kernel = kernel, tol = tol, maxIter = maxIter,
        shrinking = shrinking, cacheSizeMb = cacheSizeMb, probability = false, seed = 0w0
      } (x, y)
    }

  fun predictNuSvc (m : nu_svc_model) (x : Tensor.f64) : Tensor.i64 =
    predictSvc (#svc m) x

  (* ---- Svr, NuSvr, OneClassSvm ---- *)

  fun fitSvrCore {c : real, epsilonOpt : real option, nuOpt : real option,
                  kernel : kernel, tol : real, maxIter : int,
                  shrinking : bool, cacheSizeMb : real}
                 (x : Tensor.f64, y : Tensor.f64) : svr_model =
    let
      val () = checkPositiveFinite ("c", c)
      val () = (case epsilonOpt of SOME eps => checkNonNegFinite ("epsilon", eps) | NONE => ())
      val () = (case nuOpt of SOME nu => checkNu nu | NONE => ())
      val () = checkKernelSpec kernel
      val () = checkPositiveFinite ("tol", tol)
      val () = checkMaxIter maxIter
      val () = checkNonNegFinite ("cacheSizeMb", cacheSizeMb)

      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        case kernel of
          PrecomputedKernel =>
            if n <> p then
              MlError.fail (MlError.ShapeMismatch,
                "PrecomputedKernel requires square [n, n] training matrix")
            else ()
        | _ => ()
      val () = MlMatrix.validateTarget1d (n, y)

      val xCont = Tensor.contiguous x
      val xv = Tensor.toRealVector xCont
      val () =
        case kernel of
          PrecomputedKernel => checkPrecomputedSymmetry (xv, n)
        | _ => ()
      val yv = Tensor.toRealVector (Tensor.contiguous y)
      val rKernel = resolveKernel (kernel, p, xv)

      val cache =
        mkKernelCache (n, p, cacheSizeMb, rKernel, xv,
          case rKernel of PrecomputedKernel => SOME (Vector.tabulate (n, fn i => i)) | _ => NONE)

      val l = 2 * n
      val ySign = RealVector.tabulate (l, fn i => if i < n then 1.0 else ~1.0)
      val cVec = RealVector.tabulate (l, fn _ => c)
      val (pVec, aInit, isNu) =
        case nuOpt of
          NONE =>
            let
              val eps = valOf epsilonOpt
              val pv = RealVector.tabulate (l, fn i =>
                if i < n then eps - RealVector.sub (yv, i)
                else eps + RealVector.sub (yv, i - n))
              val av = RealVector.tabulate (l, fn _ => 0.0)
            in
              (pv, av, false)
            end
        | SOME nu =>
            let
              val sumRem = ref (c * nu * Real.fromInt n / 2.0)
              val aHalf = RealVector.tabulate (n, fn _ =>
                let val v = Real.min (c, !sumRem)
                in sumRem := Real.max (0.0, !sumRem - v); v end)
              val av = RealVector.tabulate (l, fn i => RealVector.sub (aHalf, i mod n))
              val pv = RealVector.tabulate (l, fn i =>
                if i < n then ~(RealVector.sub (yv, i)) else RealVector.sub (yv, i - n))
            in
              (pv, av, true)
            end

      val res = smoSolve {
        nSamples = n, l = l, y = ySign, pVec = pVec, cVec = cVec,
        alphaInit = aInit, cache = cache, tol = tol, maxIter = maxIter,
        shrinking = shrinking, isNu = isNu
      }
      val a = #alpha res
      val svRev = ref ([] : (int * real) list)
      val () =
        let
          fun lp i =
            if i >= n then ()
            else
              let
                val dc = RealVector.sub (a, i) - RealVector.sub (a, n + i)
              in
                if Real.abs dc > 0.0 then svRev := (i, dc) :: !svRev else ();
                lp (i + 1)
              end
        in
          lp 0
        end
      val svList = List.rev (!svRev)
      val totalSV = List.length svList
      val () =
        if totalSV > #maxSupportVectors MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "support vector count exceeds limit")
        else ()
      val supportIdx = Tensor.fromList TensorDtype.i64 ([totalSV],
        List.map (fn (idx, _) => Int64.fromInt idx) svList)
      val dualCoef = Tensor.fromList TensorDtype.f64 ([totalSV],
        List.map #2 svList)
      val supportVectors =
        if totalSV = 0 then Tensor.zeros TensorDtype.f64 [0, p]
        else MlMatrix.takeRows (xCont, supportIdx)
    in
      {
        supportIdx = supportIdx,
        supportVectors = supportVectors,
        dualCoef = dualCoef,
        intercept = ~(#rho res),
        kernel = rKernel,
        nTrainFeatures = p,
        kktViolation = #kktViolation res
      }
    end

  fun predictSvr (m : svr_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (nSamples, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        if p <> #nTrainFeatures m then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString (#nTrainFeatures m) ^ " features, got " ^ Int.toString p)
        else ()
      val totalSV = Tensor.size (#supportIdx m)
      val b = #intercept m
    in
      if totalSV = 0 then
        Tensor.full TensorDtype.f64 ([nSamples], b)
      else
        let
          val svIdxs = Vector.map Int64.toInt (Tensor.toVector (#supportIdx m))
          val kMat = computeKernelMatrix (#kernel m, x, #supportVectors m, SOME svIdxs)
          val kv = Tensor.toRealVector (Tensor.contiguous kMat)
          val dv = Tensor.toRealVector (Tensor.contiguous (#dualCoef m))
          val out = RealVector.tabulate (nSamples, fn r =>
            let
              val kOff = r * totalSV
              fun lp (s, acc) =
                if s >= totalSV then acc
                else lp (s + 1, acc + RealVector.sub (dv, s) * RealVector.sub (kv, kOff + s))
            in
              lp (0, b)
            end)
        in
          Tensor.fromRealVector ([nSamples], out)
        end
    end

  fun fitSvr (cfg : svr_config) (x : Tensor.f64, y : Tensor.f64) : svr_model =
    fitSvrCore {
      c = #c cfg, epsilonOpt = SOME (#epsilon cfg), nuOpt = NONE,
      kernel = #kernel cfg, tol = #tol cfg, maxIter = #maxIter cfg,
      shrinking = #shrinking cfg, cacheSizeMb = #cacheSizeMb cfg
    } (x, y)

  fun svrSupportVectors (m : svr_model) = {
    supportIdx = #supportIdx m,
    supportVectors = #supportVectors m,
    dualCoef = #dualCoef m,
    intercept = #intercept m,
    kernel = #kernel m
  }

  fun fromSvrSpec {supportIdx, supportVectors, dualCoef, intercept, kernel} : svr_model =
    let
      val () = validateResolvedKernel kernel
      val () =
        if not (Real.isFinite intercept) then
          MlError.fail (MlError.NonFiniteInput, "intercept must be finite")
        else ()
      val lim = MlError.defaultLimits
      val totalSV =
        case Tensor.shape supportIdx of
          [sv] => sv
        | _ => MlError.fail (MlError.ShapeMismatch, "supportIdx must be 1-D")
      val () =
        if totalSV > #maxSupportVectors lim then
          MlError.fail (MlError.LimitExceeded, "support vector count exceeds limit")
        else ()
      val (svRows, nFeat) =
        case Tensor.shape supportVectors of
          [r, c] => (r, c)
        | _ => MlError.fail (MlError.ShapeMismatch, "supportVectors must be 2-D")
      val () =
        if svRows <> totalSV then
          MlError.fail (MlError.ShapeMismatch, "supportVectors rows must match supportIdx")
        else if nFeat <= 0 then
          MlError.fail (MlError.EmptyData, "supportVectors must have >= 1 feature")
        else if nFeat > #maxFeatures lim then
          MlError.fail (MlError.LimitExceeded, "nFeatures exceeds maxFeatures")
        else ()
      val svCont = Tensor.contiguous supportVectors
      val () = checkFiniteRealVec ("supportVectors", Tensor.toRealVector svCont)
      val isPrecomp = case kernel of PrecomputedKernel => true | _ => false
      val () = Vector.app (fn v =>
        let
          val iv = Int64.toInt v handle Overflow => MlError.fail (MlError.InvalidInput, "supportIdx overflow")
        in
          if iv < 0 then MlError.fail (MlError.InvalidInput, "supportIdx must be non-negative")
          else if isPrecomp andalso iv >= nFeat then
            MlError.fail (MlError.InvalidInput, "PrecomputedKernel supportIdx out of bounds")
          else ()
        end) (Tensor.toVector supportIdx)
      val () =
        case Tensor.shape dualCoef of
          [l] => if l <> totalSV then MlError.fail (MlError.ShapeMismatch, "dualCoef length mismatch") else ()
        | [1, l] => if l <> totalSV then MlError.fail (MlError.ShapeMismatch, "dualCoef length mismatch") else ()
        | _ => MlError.fail (MlError.ShapeMismatch, "dualCoef must be 1-D")
      val dcCont = Tensor.reshape (Tensor.contiguous dualCoef, [totalSV])
      val () = checkFiniteRealVec ("dualCoef", Tensor.toRealVector dcCont)
    in
      {
        supportIdx = Tensor.contiguous supportIdx,
        supportVectors = svCont,
        dualCoef = dcCont,
        intercept = intercept,
        kernel = kernel,
        nTrainFeatures = nFeat,
        kktViolation = 0.0
      }
    end

  fun svrKktViolation (m : svr_model) : real = #kktViolation m

  fun fitNuSvr {c, nu, kernel, tol, maxIter, shrinking, cacheSizeMb} (x, y) : nu_svr_model =
    {
      svr = fitSvrCore {
        c = c, epsilonOpt = NONE, nuOpt = SOME nu, kernel = kernel,
        tol = tol, maxIter = maxIter, shrinking = shrinking, cacheSizeMb = cacheSizeMb
      } (x, y)
    }

  fun predictNuSvr (m : nu_svr_model) (x : Tensor.f64) : Tensor.f64 =
    predictSvr (#svr m) x

  fun fitOneClassSvm {nu, kernel, tol, maxIter, shrinking, cacheSizeMb} (x : Tensor.f64)
      : one_class_model =
    let
      val () = checkNu nu
      val () = checkKernelSpec kernel
      val () = checkPositiveFinite ("tol", tol)
      val () = checkMaxIter maxIter
      val () = checkNonNegFinite ("cacheSizeMb", cacheSizeMb)

      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        case kernel of
          PrecomputedKernel =>
            if n <> p then
              MlError.fail (MlError.ShapeMismatch,
                "PrecomputedKernel requires square [n, n] matrix")
            else ()
        | _ => ()
      val xCont = Tensor.contiguous x
      val xv = Tensor.toRealVector xCont
      val () =
        case kernel of
          PrecomputedKernel => checkPrecomputedSymmetry (xv, n)
        | _ => ()
      val rKernel = resolveKernel (kernel, p, xv)
      val cache =
        mkKernelCache (n, p, cacheSizeMb, rKernel, xv,
          case rKernel of PrecomputedKernel => SOME (Vector.tabulate (n, fn i => i)) | _ => NONE)

      val targetSum = nu * Real.fromInt n
      val nOnes = Real.floor targetSum
      val aInit = RealVector.tabulate (n, fn i =>
        if i < nOnes then 1.0
        else if i = nOnes then Real.max (0.0, targetSum - Real.fromInt nOnes)
        else 0.0)
      val yOnes = RealVector.tabulate (n, fn _ => 1.0)
      val pZeros = RealVector.tabulate (n, fn _ => 0.0)
      val cOnes = RealVector.tabulate (n, fn _ => 1.0)

      val res = smoSolve {
        nSamples = n, l = n, y = yOnes, pVec = pZeros, cVec = cOnes,
        alphaInit = aInit, cache = cache, tol = tol, maxIter = maxIter,
        shrinking = shrinking, isNu = false
      }
      val a = #alpha res
      val svRev = ref ([] : (int * real) list)
      val () =
        let
          fun lp i =
            if i >= n then ()
            else
              let val ai = RealVector.sub (a, i)
              in
                if ai > 0.0 then svRev := (i, ai) :: !svRev else ();
                lp (i + 1)
              end
        in
          lp 0
        end
      val svList = List.rev (!svRev)
      val totalSV = List.length svList
      val supportIdx = Tensor.fromList TensorDtype.i64 ([totalSV],
        List.map (fn (idx, _) => Int64.fromInt idx) svList)
      val dualCoef = Tensor.fromList TensorDtype.f64 ([totalSV], List.map #2 svList)
      val supportVectors =
        if totalSV = 0 then Tensor.zeros TensorDtype.f64 [0, p]
        else MlMatrix.takeRows (xCont, supportIdx)
    in
      {
        supportIdx = supportIdx,
        supportVectors = supportVectors,
        dualCoef = dualCoef,
        intercept = ~(#rho res),
        kernel = rKernel,
        nTrainFeatures = p,
        kktViolation = #kktViolation res
      }
    end

  fun decisionFunctionOneClass (m : one_class_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (nSamples, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        if p <> #nTrainFeatures m then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString (#nTrainFeatures m) ^ " features, got " ^ Int.toString p)
        else ()
      val totalSV = Tensor.size (#supportIdx m)
      val b = #intercept m
    in
      if totalSV = 0 then
        Tensor.full TensorDtype.f64 ([nSamples], b)
      else
        let
          val svIdxs = Vector.map Int64.toInt (Tensor.toVector (#supportIdx m))
          val kMat = computeKernelMatrix (#kernel m, x, #supportVectors m, SOME svIdxs)
          val kv = Tensor.toRealVector (Tensor.contiguous kMat)
          val dv = Tensor.toRealVector (Tensor.contiguous (#dualCoef m))
          val out = RealVector.tabulate (nSamples, fn r =>
            let
              val kOff = r * totalSV
              fun lp (s, acc) =
                if s >= totalSV then acc
                else lp (s + 1, acc + RealVector.sub (dv, s) * RealVector.sub (kv, kOff + s))
            in
              lp (0, b)
            end)
        in
          Tensor.fromRealVector ([nSamples], out)
        end
    end

  fun predictOneClass (m : one_class_model) (x : Tensor.f64) : Tensor.i64 =
    let
      val scores = decisionFunctionOneClass m x
      val sv = Tensor.toRealVector (Tensor.contiguous scores)
      val n = RealVector.length sv
    in
      Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
        if RealVector.sub (sv, i) >= 0.0 then Int64.fromInt 1 else Int64.fromInt ~1))
    end

  (* ---- LIBLINEAR Coordinate Descent (`LinearSvc`, `LinearSvr`) ---- *)

  datatype design_rep =
      DENSE_MAT of int * int * RealVector.vector
    | SPARSE_MAT of int * int * SparseMat.f64 * int vector * int vector * RealVector.vector

  fun inspectDesign (d : MlMatrix.design) : design_rep =
    case d of
      MlMatrix.Dense x =>
        let
          val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
          val xv = Tensor.toRealVector (Tensor.contiguous x)
        in
          DENSE_MAT (n, p, xv)
        end
    | MlMatrix.Sparse a0 =>
        let
          val (n, p) = MlMatrix.validateSparse a0
          val a = SparseMat.toCsr a0
        in
          SPARSE_MAT (n, p, a, SparseMat.rowPtr a, SparseMat.colIdx a, SparseMat.valuesReal a)
        end

  fun rowNormSqDesign (rep : design_rep, biasSq : real) : RealVector.vector =
    case rep of
      DENSE_MAT (n, p, xv) =>
        RealVector.tabulate (n, fn i =>
          let
            val base = i * p
            fun lp (c, acc) =
              if c >= p then acc + biasSq
              else
                let val v = RealVector.sub (xv, base + c)
                in lp (c + 1, acc + v * v) end
          in
            lp (0, 0.0)
          end)
    | SPARSE_MAT (n, _, _, rp, _, vals) =>
        RealVector.tabulate (n, fn i =>
          let
            val lo = Vector.sub (rp, i)
            val hi = Vector.sub (rp, i + 1)
            fun lp (k, acc) =
              if k >= hi then acc + biasSq
              else
                let val v = RealVector.sub (vals, k)
                in lp (k + 1, acc + v * v) end
          in
            lp (lo, 0.0)
          end)

  fun dotRowW (rep : design_rep, row : int, w : RealArray.array, p : int,
               fitIntercept : bool) : real =
    let
      val bTerm = if fitIntercept then RealArray.sub (w, p) else 0.0
    in
      case rep of
        DENSE_MAT (_, _, xv) =>
          let
            val base = row * p
            fun lp (c, acc) =
              if c >= p then acc
              else lp (c + 1, acc + RealArray.sub (w, c) * RealVector.sub (xv, base + c))
          in
            lp (0, bTerm)
          end
      | SPARSE_MAT (_, _, _, rp, ci, vals) =>
          let
            val lo = Vector.sub (rp, row)
            val hi = Vector.sub (rp, row + 1)
            fun lp (k, acc) =
              if k >= hi then acc
              else
                let val col = Vector.sub (ci, k)
                in lp (k + 1, acc + RealArray.sub (w, col) * RealVector.sub (vals, k)) end
          in
            lp (lo, bTerm)
          end
    end

  fun addScaledRowToW (rep : design_rep, row : int, scale : real, w : RealArray.array,
                       p : int, fitIntercept : bool) : unit =
    let
      val () =
        if fitIntercept then RealArray.update (w, p, RealArray.sub (w, p) + scale)
        else ()
    in
      case rep of
        DENSE_MAT (_, _, xv) =>
          let
            val base = row * p
            fun lp c =
              if c >= p then ()
              else
                (RealArray.update (w, c, RealArray.sub (w, c) + scale * RealVector.sub (xv, base + c));
                 lp (c + 1))
          in
            lp 0
          end
      | SPARSE_MAT (_, _, _, rp, ci, vals) =>
          let
            val lo = Vector.sub (rp, row)
            val hi = Vector.sub (rp, row + 1)
            fun lp k =
              if k >= hi then ()
              else
                let val col = Vector.sub (ci, k)
                in
                  RealArray.update (w, col, RealArray.sub (w, col) + scale * RealVector.sub (vals, k));
                  lp (k + 1)
                end
          in
            lp lo
          end
    end

  fun shuffleIntSlice (arr : int array, len : int, g0 : Random.gen) : Random.gen =
    let
      fun lp (i, g) =
        if i >= len then g
        else
          let
            val (w, g') = Random.below (Word64.fromInt (len - i)) g
            val j = i + Word64.toInt w
            val tmp = Array.sub (arr, i)
          in
            Array.update (arr, i, Array.sub (arr, j));
            Array.update (arr, j, tmp);
            lp (i + 1, g')
          end
    in
      lp (0, g0)
    end

  (* L2-regularized L1/L2-hinge SVC Dual Coordinate Descent (Hsieh et al. 2008) *)
  fun solveL2SvcDual (rep : design_rep, n : int, p : int, yBin : RealVector.vector,
                     c : real, loss : linear_loss, fitIntercept : bool,
                     tol : real, maxIter : int, g0 : Random.gen) : RealVector.vector * real =
    let
      val wLen = if fitIntercept then p + 1 else p
      val w = RealArray.array (wLen, 0.0)
      val alpha = RealArray.array (n, 0.0)
      val biasSq = if fitIntercept then 1.0 else 0.0
      val xNormSq = rowNormSqDesign (rep, biasSq)
      val (diagVal, upperVal) =
        case loss of
          L1Hinge => (0.0, c)
        | L2SquaredHinge => (0.5 / c, Real.posInf)
      val qd = RealVector.tabulate (n, fn i => RealVector.sub (xNormSq, i) + diagVal)
      val index = Array.tabulate (n, fn i => i)
      val activeSize = ref n

      fun epoch (iter : int, pgMaxOld : real, pgMinOld : real, g : Random.gen) : unit =
        if iter >= maxIter then ()
        else
          let
            val g' = shuffleIntSlice (index, !activeSize, g)
            val pgMaxNew = ref Real.negInf
            val pgMinNew = ref Real.posInf
            val s = ref 0
            val () =
              while !s < !activeSize do
                let
                  val i = Array.sub (index, !s)
                  val yi = RealVector.sub (yBin, i)
                  val qi = RealVector.sub (qd, i)
                in
                  if qi <= 0.0 then
                    s := !s + 1
                  else
                    let
                      val gVal = yi * dotRowW (rep, i, w, p, fitIntercept) - 1.0 + diagVal * RealArray.sub (alpha, i)
                      val ai = RealArray.sub (alpha, i)
                      val (pg, shrunk) =
                        if Real.== (ai, 0.0) then
                          if gVal > pgMaxOld then
                            let
                              val last = !activeSize - 1
                            in
                              activeSize := last;
                              Array.update (index, !s, Array.sub (index, last));
                              Array.update (index, last, i);
                              s := !s - 1;
                              (0.0, true)
                            end
                          else (Real.min (gVal, 0.0), false)
                        else if Real.== (ai, upperVal) then
                          if gVal < pgMinOld then
                            let
                              val last = !activeSize - 1
                            in
                              activeSize := last;
                              Array.update (index, !s, Array.sub (index, last));
                              Array.update (index, last, i);
                              s := !s - 1;
                              (0.0, true)
                            end
                          else (Real.max (gVal, 0.0), false)
                        else
                          (gVal, false)
                    in
                      if not shrunk then
                        (if pg > !pgMaxNew then pgMaxNew := pg else ();
                         if pg < !pgMinNew then pgMinNew := pg else ();
                         if Real.abs pg > 1.0e~12 then
                           let
                             val newA = Real.min (Real.max (ai - gVal / qi, 0.0), upperVal)
                             val d = (newA - ai) * yi
                           in
                             RealArray.update (alpha, i, newA);
                             addScaledRowToW (rep, i, d, w, p, fitIntercept)
                           end
                         else ())
                      else ();
                      s := !s + 1
                    end
                end
            val gap = !pgMaxNew - !pgMinNew
            val nextMax = if !pgMaxNew <= 0.0 then Real.posInf else !pgMaxNew
            val nextMin = if !pgMinNew >= 0.0 then Real.negInf else !pgMinNew
          in
            if gap <= tol then
              if !activeSize = n then ()
              else
                (activeSize := n;
                 epoch (iter + 1, Real.posInf, Real.negInf, g'))
            else
              epoch (iter + 1, nextMax, nextMin, g')
          end

      val () = epoch (0, Real.posInf, Real.negInf, g0)
      val coefVec = RealVector.tabulate (p, fn j => RealArray.sub (w, j))
      val interceptVal = if fitIntercept then RealArray.sub (w, p) else 0.0
    in
      (coefVec, interceptVal)
    end

  (* L1-regularized L2-hinge SVC Primal Coordinate Descent (Yuan et al. 2010, LIBLINEAR L1R_L2LOSS_SVC) *)
  fun solveL1L2SvcPrimal (rep : design_rep, n : int, p : int, yBin : RealVector.vector,
                          c : real, fitIntercept : bool, tol : real,
                          maxIter : int, g0 : Random.gen) : RealVector.vector * real =
    let
      val wLen = if fitIntercept then p + 1 else p
      val w = RealArray.array (wLen, 0.0)
      val b = RealArray.array (n, 1.0) (* b[i] = 1 - y_i * w^T x_i *)

      (* Build CSC representation of X_aug: col j -> (row, y_r * x_{r,j}) *)
      val (colPtr, colRow, colVal) =
        case rep of
          DENSE_MAT (_, _, xv) =>
            let
              val cp = Vector.tabulate (wLen + 1, fn j => j * n)
              val cr = Vector.tabulate (wLen * n, fn idx => idx mod n)
              val cv = RealVector.tabulate (wLen * n, fn idx =>
                let
                  val j = idx div n
                  val r = idx mod n
                  val xrj = if j < p then RealVector.sub (xv, r * p + j) else 1.0
                in
                  RealVector.sub (yBin, r) * xrj
                end)
            in
              (cp, cr, cv)
            end
        | SPARSE_MAT (_, _, a, _, _, _) =>
            let
              val at = SparseMat.toCsr (SparseMat.transpose a)
              val rp = SparseMat.rowPtr at
              val ci = SparseMat.colIdx at
              val vals = SparseMat.valuesReal at
              val nnz = SparseMat.nnz at
            in
              if not fitIntercept then
                let
                  val cv = RealVector.tabulate (nnz, fn k =>
                    RealVector.sub (yBin, Vector.sub (ci, k)) * RealVector.sub (vals, k))
                in
                  (rp, ci, cv)
                end
              else
                let
                  val cp = Vector.tabulate (p + 2, fn j =>
                    if j <= p then Vector.sub (rp, j) else nnz + n)
                  val cr = Vector.tabulate (nnz + n, fn k =>
                    if k < nnz then Vector.sub (ci, k) else k - nnz)
                  val cv = RealVector.tabulate (nnz + n, fn k =>
                    if k < nnz then RealVector.sub (yBin, Vector.sub (ci, k)) * RealVector.sub (vals, k)
                    else RealVector.sub (yBin, k - nnz))
                in
                  (cp, cr, cv)
                end
            end

      val index = Array.tabulate (wLen, fn j => j)
      val activeSize = ref wLen
      val eps = tol
      val l1Penalty = 1.0 (* ||w||_1 + C * sum max(0, 1 - y w^T x)^2 *)

      fun evalCoord (j : int) : real * real * real =
        let
          val lo = Vector.sub (colPtr, j)
          val hi = Vector.sub (colPtr, j + 1)
          fun lp (k, gp, hp, lossOld) =
            if k >= hi then (gp, hp, lossOld)
            else
              let
                val r = Vector.sub (colRow, k)
                val br = RealArray.sub (b, r)
              in
                if br > 0.0 then
                  let
                    val v = RealVector.sub (colVal, k)
                  in
                    lp (k + 1, gp - 2.0 * c * br * v, hp + 2.0 * c * v * v, lossOld + c * br * br)
                  end
                else
                  lp (k + 1, gp, hp, lossOld)
              end
          val (gp, hp, lossOld) = lp (lo, 0.0, 0.0, 0.0)
        in
          (gp, Real.max (hp, 1.0e~12), lossOld)
        end

      fun newtonStep (j : int, gp : real, hp : real) : real =
        if j = p andalso fitIntercept then
          (* Bias is unregularized in standard L1 linear SVC *)
          ~gp / hp
        else
          let
            val wj = RealArray.sub (w, j)
            val gpP = gp + l1Penalty
            val gpN = gp - l1Penalty
          in
            if gpP < ~hp * wj then ~(gpP / hp)
            else if gpN > ~hp * wj then ~(gpN / hp)
            else ~wj
          end

      fun epoch (iter : int, gMaxOld : real, g : Random.gen) : unit =
        if iter >= maxIter then ()
        else
          let
            val g' = shuffleIntSlice (index, !activeSize, g)
            val gMaxNew = ref 0.0
            val s = ref 0
            val () =
              while !s < !activeSize do
                let
                  val j = Array.sub (index, !s)
                  val (gp, hp, _) = evalCoord j
                  val wj = RealArray.sub (w, j)
                  val regJ = if j = p andalso fitIntercept then 0.0 else l1Penalty
                  val (viol, shrunk) =
                    if Real.== (wj, 0.0) then
                      if gp < ~regJ then (~(gp + regJ), false)
                      else if gp > regJ then (gp - regJ, false)
                      else if gp + regJ > gMaxOld andalso gp - regJ < ~gMaxOld then
                        let
                          val last = !activeSize - 1
                        in
                          activeSize := last;
                          Array.update (index, !s, Array.sub (index, last));
                          Array.update (index, last, j);
                          s := !s - 1;
                          (0.0, true)
                        end
                      else (0.0, false)
                    else if wj > 0.0 then (Real.abs (gp + regJ), false)
                    else (Real.abs (gp - regJ), false)
                in
                  if not shrunk then
                    (if viol > !gMaxNew then gMaxNew := viol else ();
                     if viol > 1.0e~12 then
                       let
                         val d0 = newtonStep (j, gp, hp)
                         val lo = Vector.sub (colPtr, j)
                         val hi = Vector.sub (colPtr, j + 1)
                         fun linesearch (step, trials) =
                           if trials >= 40 then 0.0
                           else
                             let
                               val d = step * d0
                               val wNew = wj + d
                               val regDiff = regJ * (Real.abs wNew - Real.abs wj)
                               fun evalB (k, acc) =
                                 if k >= hi then acc
                                 else
                                   let
                                     val r = Vector.sub (colRow, k)
                                     val bOld = RealArray.sub (b, r)
                                     val bNew = bOld - d * RealVector.sub (colVal, k)
                                     val oTerm = if bOld > 0.0 then bOld * bOld else 0.0
                                     val nTerm = if bNew > 0.0 then bNew * bNew else 0.0
                                   in
                                     evalB (k + 1, acc + c * (nTerm - oTerm))
                                   end
                               val objDiff = regDiff + evalB (lo, 0.0)
                               val cond = 0.01 * (regDiff + gp * d)
                             in
                               if objDiff <= cond orelse (objDiff <= 0.0 andalso Real.abs cond <= 1.0e~12) then d
                               else linesearch (step * 0.5, trials + 1)
                             end
                         val d = linesearch (1.0, 0)
                       in
                         if not (Real.== (d, 0.0)) then
                           let
                             fun updB k =
                               if k >= hi then ()
                               else
                                 let val r = Vector.sub (colRow, k)
                                 in
                                   RealArray.update (b, r, RealArray.sub (b, r) - d * RealVector.sub (colVal, k));
                                   updB (k + 1)
                                 end
                           in
                             RealArray.update (w, j, wj + d);
                             updB lo
                           end
                         else ()
                       end
                     else ())
                  else ();
                  s := !s + 1
                end
          in
            if !gMaxNew <= eps then
              if !activeSize = wLen then ()
              else (activeSize := wLen; epoch (iter + 1, Real.posInf, g'))
            else
              epoch (iter + 1, !gMaxNew, g')
          end

      val () = epoch (0, Real.posInf, g0)
      val coefVec = RealVector.tabulate (p, fn j => RealArray.sub (w, j))
      val interceptVal = if fitIntercept then RealArray.sub (w, p) else 0.0
    in
      (coefVec, interceptVal)
    end

  (* L1-regularized L1-hinge SVC via smoothed proximal gradient (FISTA) *)
  fun solveL1L1SvcProx (rep : design_rep, n : int, p : int, yBin : RealVector.vector,
                        c : real, fitIntercept : bool, tol : real,
                        maxIter : int) : RealVector.vector * real =
    let
      val wLen = if fitIntercept then p + 1 else p
      val w = RealArray.array (wLen, 0.0)
      val z = RealArray.array (wLen, 0.0)
      val grad = RealArray.array (wLen, 0.0)
      val xNormSq = rowNormSqDesign (rep, if fitIntercept then 1.0 else 0.0)
      val sumNorm =
        let
          fun lp (i, acc) = if i >= n then acc else lp (i + 1, acc + RealVector.sub (xNormSq, i))
        in lp (0, 0.0) end
      val gammaSmooth = 0.05
      val lip = Real.max (1.0, c * sumNorm / gammaSmooth)
      val step = 1.0 / lip
      fun softThresh (v : real, th : real) : real =
        if v > th then v - th else if v < ~th then v + th else 0.0
      fun loop (iter : int, t : real) : unit =
        if iter >= maxIter then ()
        else
          let
            val () = RealArray.modify (fn _ => 0.0) grad
            val () =
              let
                fun lp i =
                  if i >= n then ()
                  else
                    let
                      val yi = RealVector.sub (yBin, i)
                      val margin = yi * dotRowW (rep, i, z, p, fitIntercept)
                      val u = 1.0 - margin
                      val coeff =
                        if u <= 0.0 then 0.0
                        else if u < gammaSmooth then ~(c * yi * (u / gammaSmooth))
                        else ~(c * yi)
                    in
                      if not (Real.== (coeff, 0.0)) then
                        addScaledRowToW (rep, i, coeff, grad, p, fitIntercept)
                      else ();
                      lp (i + 1)
                    end
              in
                lp 0
              end
            val tNext = 0.5 * (1.0 + Math.sqrt (1.0 + 4.0 * t * t))
            val beta = (t - 1.0) / tNext
            val maxDiff = ref 0.0
            fun updJ j =
              if j >= wLen then ()
              else
                let
                  val wOld = RealArray.sub (w, j)
                  val v = RealArray.sub (z, j) - step * RealArray.sub (grad, j)
                  val wNew =
                    if j = p andalso fitIntercept then v else softThresh (v, step)
                  val d = Real.abs (wNew - wOld)
                in
                  if d > !maxDiff then maxDiff := d else ();
                  RealArray.update (w, j, wNew);
                  RealArray.update (z, j, wNew + beta * (wNew - wOld));
                  updJ (j + 1)
                end
            val () = updJ 0
          in
            if !maxDiff <= tol * step then ()
            else loop (iter + 1, tNext)
          end
      val () = loop (0, 1.0)
      val coefVec = RealVector.tabulate (p, fn j => RealArray.sub (w, j))
      val interceptVal = if fitIntercept then RealArray.sub (w, p) else 0.0
    in
      (coefVec, interceptVal)
    end

  fun fitLinearSvc (cfg : linear_config) (x : MlMatrix.design, y : Tensor.i64) : linear_svc_model =
    let
      val () = checkPositiveFinite ("c", #c cfg)
      val () = checkPositiveFinite ("tol", #tol cfg)
      val () = checkMaxIter (#maxIter cfg)
      val rep = inspectDesign x
      val (n, p) =
        case rep of
          DENSE_MAT (r, c, _) => (r, c)
        | SPARSE_MAT (r, c, _, _, _, _) => (r, c)
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val () =
        if k < 2 then
          MlError.fail (MlError.InvalidLabel, "LinearSvc requires at least 2 distinct classes")
        else ()
      val cv = Tensor.toVector classes
      val yv = Tensor.toVector y
      val nModels = if k = 2 then 1 else k
      val coefArr = RealArray.array (nModels * p, 0.0)
      val intArr = RealArray.array (nModels, 0.0)
      val g0 = Random.fromSeed (#seed cfg)

      fun fitOne (posClass : Int64.int, mIdx : int, g : Random.gen) : Random.gen =
        let
          val (g1, g2) = Random.split g
          val yBin = RealVector.tabulate (n, fn i =>
            if Vector.sub (yv, i) = posClass then 1.0 else ~1.0)
          val (wVec, bVal) =
            case (#penalty cfg, #loss cfg) of
              (PenaltyL2, _) =>
                solveL2SvcDual (rep, n, p, yBin, #c cfg, #loss cfg, #fitIntercept cfg,
                  #tol cfg, #maxIter cfg, g1)
            | (PenaltyL1, L2SquaredHinge) =>
                solveL1L2SvcPrimal (rep, n, p, yBin, #c cfg, #fitIntercept cfg,
                  #tol cfg, #maxIter cfg, g1)
            | (PenaltyL1, L1Hinge) =>
                solveL1L1SvcProx (rep, n, p, yBin, #c cfg, #fitIntercept cfg,
                  #tol cfg, #maxIter cfg)
          val dstOff = mIdx * p
          fun cp j =
            if j >= p then ()
            else (RealArray.update (coefArr, dstOff + j, RealVector.sub (wVec, j)); cp (j + 1))
        in
          cp 0;
          RealArray.update (intArr, mIdx, bVal);
          g2
        end

      val _ =
        if k = 2 then
          fitOne (Vector.sub (cv, 1), 0, g0)
        else
          let
            fun lp (cIdx, g) =
              if cIdx >= k then g
              else lp (cIdx + 1, fitOne (Vector.sub (cv, cIdx), cIdx, g))
          in
            lp (0, g0)
          end
    in
      {
        classes = classes,
        coef = Tensor.fromRealVector ([nModels, p], RealArray.vector coefArr),
        intercept = Tensor.fromRealVector ([nModels], RealArray.vector intArr),
        nFeatures = p
      }
    end

  fun decisionFunctionLinearSvc (m : linear_svc_model) (x : MlMatrix.design) : Tensor.f64 =
    let
      val rep = inspectDesign x
      val (n, p) =
        case rep of
          DENSE_MAT (r, c, _) => (r, c)
        | SPARSE_MAT (r, c, _, _, _, _) => (r, c)
      val () =
        if p <> #nFeatures m then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString (#nFeatures m) ^ " features, got " ^ Int.toString p)
        else ()
      val k = Tensor.size (#classes m)
      val nModels = if k = 2 then 1 else k
      val scores2d =
        case rep of
          DENSE_MAT (_, _, _) =>
            let
              val dx =
                case x of
                  MlMatrix.Dense t => Tensor.contiguous t
                | _ => MlError.fail (MlError.InvalidInput, "unreachable")
              val prod = Blas.gemm {
                transA = Blas.NoTrans, transB = Blas.Trans,
                alpha = 1.0, a = dx, b = #coef m, beta = 0.0, c = NONE
              }
              val int2d = Tensor.reshape (#intercept m, [1, nModels])
            in
              Tensor.add (prod, int2d)
            end
        | SPARSE_MAT (_, _, a, _, _, _) =>
            let
              val prod = SparseMat.matMulDense (a, Tensor.transpose (#coef m))
              val int2d = Tensor.reshape (#intercept m, [1, nModels])
            in
              Tensor.add (prod, int2d)
            end
    in
      if k = 2 then
        Tensor.reshape (scores2d, [n])
      else
        scores2d
    end

  fun predictLinearSvc (m : linear_svc_model) (x : MlMatrix.design) : Tensor.i64 =
    let
      val scores = decisionFunctionLinearSvc m x
      val cv = Tensor.toVector (#classes m)
      val k = Vector.length cv
    in
      if k = 2 then
        let
          val sv = Tensor.toRealVector (Tensor.contiguous scores)
          val n = RealVector.length sv
          val c0 = Vector.sub (cv, 0)
          val c1 = Vector.sub (cv, 1)
        in
          Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
            if RealVector.sub (sv, i) >= 0.0 then c1 else c0))
        end
      else
        let
          val idx = Tensor.argmax {axis = SOME 1, keepdims = false} scores
          val iv = Tensor.toVector idx
        in
          Tensor.fromVector TensorDtype.i64 ([Vector.length iv],
            Vector.map (fn i => Vector.sub (cv, Int64.toInt i)) iv)
        end
    end

  fun linearSvcParams (m : linear_svc_model) = {
    classes = #classes m,
    coef = #coef m,
    intercept = #intercept m
  }

  fun fromLinearSvcSpec {classes, coef, intercept} : linear_svc_model =
    let
      val lim = MlError.defaultLimits
      val k =
        case Tensor.shape classes of
          [c] => c
        | _ => MlError.fail (MlError.ShapeMismatch, "classes must be 1-D")
      val () =
        if k < 2 then MlError.fail (MlError.InvalidLabel, "fromLinearSvcSpec requires >= 2 classes")
        else if k > #maxClasses lim then
          MlError.fail (MlError.LimitExceeded, "classes exceeds maxClasses")
        else ()
      val _ = MlMatrix.validateLabels (k, classes)
      val cv = Tensor.toVector classes
      val () =
        let
          fun chkSorted i =
            if i >= k - 1 then ()
            else if Vector.sub (cv, i) >= Vector.sub (cv, i + 1) then
              MlError.fail (MlError.InvalidLabel, "classes must be strictly ascending")
            else chkSorted (i + 1)
        in
          chkSorted 0
        end
      val nModels = if k = 2 then 1 else k
      val (rCoef, p) =
        case Tensor.shape coef of
          [r, c] => (r, c)
        | _ => MlError.fail (MlError.ShapeMismatch, "coef must be 2-D [nModels, nFeatures]")
      val () =
        if rCoef <> nModels then
          MlError.fail (MlError.ShapeMismatch, "coef row count mismatch")
        else if p <= 0 then
          MlError.fail (MlError.EmptyData, "coef must have >= 1 feature")
        else if p > #maxFeatures lim then
          MlError.fail (MlError.LimitExceeded, "coef feature count exceeds maxFeatures")
        else ()
      val coefCont = Tensor.contiguous coef
      val () = checkFiniteRealVec ("coef", Tensor.toRealVector coefCont)
      val () =
        case Tensor.shape intercept of
          [l] => if l <> nModels then MlError.fail (MlError.ShapeMismatch, "intercept length mismatch") else ()
        | _ => MlError.fail (MlError.ShapeMismatch, "intercept must be 1-D")
      val intCont = Tensor.contiguous intercept
      val () = checkFiniteRealVec ("intercept", Tensor.toRealVector intCont)
    in
      {
        classes = Tensor.contiguous classes,
        coef = coefCont,
        intercept = intCont,
        nFeatures = p
      }
    end

  (* ---- LIBLINEAR LinearSvr (Ho & Lin 2012 1n-Variable Dual CD) ---- *)

  fun fitLinearSvr {c, epsilon, fitIntercept, tol, maxIter, seed}
                   (x : MlMatrix.design, y : Tensor.f64) : linear_svr_model =
    let
      val () = checkPositiveFinite ("c", c)
      val () = checkNonNegFinite ("epsilon", epsilon)
      val () = checkPositiveFinite ("tol", tol)
      val () = checkMaxIter maxIter
      val rep = inspectDesign x
      val (n, p) =
        case rep of
          DENSE_MAT (r, col, _) => (r, col)
        | SPARSE_MAT (r, col, _, _, _, _) => (r, col)
      val () = MlMatrix.validateTarget1d (n, y)
      val yv = Tensor.toRealVector (Tensor.contiguous y)

      val wLen = if fitIntercept then p + 1 else p
      val w = RealArray.array (wLen, 0.0)
      val beta = RealArray.array (n, 0.0)
      val biasSq = if fitIntercept then 1.0 else 0.0
      val qd = rowNormSqDesign (rep, biasSq)
      val index = Array.tabulate (n, fn i => i)
      val activeSize = ref n
      val g0 = Random.fromSeed seed

      fun epoch (iter : int, gMaxOld : real, g : Random.gen) : unit =
        if iter >= maxIter then ()
        else
          let
            val g' = shuffleIntSlice (index, !activeSize, g)
            val gMaxNew = ref 0.0
            val s = ref 0
            val () =
              while !s < !activeSize do
                let
                  val i = Array.sub (index, !s)
                  val qi = RealVector.sub (qd, i)
                in
                  if qi <= 0.0 then
                    s := !s + 1
                  else
                    let
                      val yi = RealVector.sub (yv, i)
                      val bi = RealArray.sub (beta, i)
                      val predErr = dotRowW (rep, i, w, p, fitIntercept) - yi
                      val gP = predErr + epsilon
                      val gN = predErr - epsilon
                      val (violation, shrunk) =
                        if bi >= c then
                          if gP < ~gMaxOld then
                            let val last = !activeSize - 1
                            in
                              activeSize := last;
                              Array.update (index, !s, Array.sub (index, last));
                              Array.update (index, last, i);
                              s := !s - 1;
                              (0.0, true)
                            end
                          else (Real.max (0.0, gP), false)
                        else if bi <= ~c then
                          if gN > gMaxOld then
                            let val last = !activeSize - 1
                            in
                              activeSize := last;
                              Array.update (index, !s, Array.sub (index, last));
                              Array.update (index, last, i);
                              s := !s - 1;
                              (0.0, true)
                            end
                          else (Real.max (0.0, ~gN), false)
                        else if bi > 0.0 then
                          (Real.abs gP, false)
                        else if bi < 0.0 then
                          (Real.abs gN, false)
                        else (* bi = 0 *)
                          (Real.max (Real.max (0.0, ~gP), Real.max (0.0, gN)), false)
                    in
                      if not shrunk then
                        (if violation > !gMaxNew then gMaxNew := violation else ();
                         if violation > 1.0e~12 then
                           let
                             val newB0 =
                               if bi > 0.0 then
                                 let val cand = bi - gP / qi
                                 in if cand >= 0.0 then cand else Real.min (0.0, ~((gN - qi * bi) / qi)) end
                               else if bi < 0.0 then
                                 let val cand = bi - gN / qi
                                 in if cand <= 0.0 then cand else Real.max (0.0, ~((gP - qi * bi) / qi)) end
                               else
                                 if gP < 0.0 then ~(gP / qi)
                                 else if gN > 0.0 then ~(gN / qi)
                                 else 0.0
                             val newB = Real.min (c, Real.max (~c, newB0))
                             val d = newB - bi
                           in
                             if not (Real.== (d, 0.0)) then
                               (RealArray.update (beta, i, newB);
                                addScaledRowToW (rep, i, d, w, p, fitIntercept))
                             else ()
                           end
                         else ())
                      else ();
                      s := !s + 1
                    end
                end
          in
            if !gMaxNew <= tol then
              if !activeSize = n then ()
              else (activeSize := n; epoch (iter + 1, Real.posInf, g'))
            else
              epoch (iter + 1, !gMaxNew, g')
          end

      val () = epoch (0, Real.posInf, g0)
      val coefVec = RealVector.tabulate (p, fn j => RealArray.sub (w, j))
      val interceptVal = if fitIntercept then RealArray.sub (w, p) else 0.0
    in
      {
        coef = Tensor.fromRealVector ([p], coefVec),
        intercept = interceptVal,
        nFeatures = p
      }
    end

  fun predictLinearSvr (m : linear_svr_model) (x : MlMatrix.design) : Tensor.f64 =
    let
      val rep = inspectDesign x
      val (n, p) =
        case rep of
          DENSE_MAT (r, col, _) => (r, col)
        | SPARSE_MAT (r, col, _, _, _, _) => (r, col)
      val () =
        if p <> #nFeatures m then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString (#nFeatures m) ^ " features, got " ^ Int.toString p)
        else ()
      val wCol = Tensor.reshape (#coef m, [p, 1])
      val prod =
        case x of
          MlMatrix.Dense t =>
            Tensor.reshape (Blas.matmul (Tensor.contiguous t, wCol), [n])
        | MlMatrix.Sparse a =>
            Tensor.reshape (SparseMat.matMulDense (a, wCol), [n])
    in
      Tensor.add (prod, Tensor.scalar TensorDtype.f64 (#intercept m))
    end

  fun linearSvrParams (m : linear_svr_model) = {
    coef = #coef m,
    intercept = #intercept m
  }

  fun fromLinearSvrSpec {coef, intercept} : linear_svr_model =
    let
      val () =
        if not (Real.isFinite intercept) then
          MlError.fail (MlError.NonFiniteInput, "intercept must be finite")
        else ()
      val lim = MlError.defaultLimits
      val p =
        case Tensor.shape coef of
          [c] => c
        | _ => MlError.fail (MlError.ShapeMismatch, "coef must be 1-D [nFeatures]")
      val () =
        if p <= 0 then MlError.fail (MlError.EmptyData, "coef must have >= 1 feature")
        else if p > #maxFeatures lim then
          MlError.fail (MlError.LimitExceeded, "coef feature count exceeds maxFeatures")
        else ()
      val coefCont = Tensor.contiguous coef
      val () = checkFiniteRealVec ("coef", Tensor.toRealVector coefCont)
    in
      {
        coef = coefCont,
        intercept = intercept,
        nFeatures = p
      }
    end

  (* ---- First-Class `MlPipe` Adapters ---- *)

  fun asSvc (cfg : svc_config) : MlPipe.classifier_spec = {
    name = "Svc",
    fit = fn (x, y, _) =>
      let
        val m = fitSvc cfg (x, y)
      in
        {
          name = "Svc",
          classes = #classes m,
          predict = predictSvc m,
          predictProba = if #probability cfg then SOME (predictProbaSvc m) else NONE,
          decisionFunction = SOME (decisionFunctionSvc m)
        }
      end
  }

  fun asNuSvc cfg : MlPipe.classifier_spec = {
    name = "NuSvc",
    fit = fn (x, y, _) =>
      let
        val m = fitNuSvc cfg (x, y)
      in
        {
          name = "NuSvc",
          classes = #classes (#svc m),
          predict = predictNuSvc m,
          predictProba = NONE,
          decisionFunction = SOME (decisionFunctionSvc (#svc m))
        }
      end
  }

  fun asSvr (cfg : svr_config) : MlPipe.regressor_spec = {
    name = "Svr",
    fit = fn (x, y, _) =>
      let
        val m = fitSvr cfg (x, y)
      in
        {
          name = "Svr",
          predict = predictSvr m
        }
      end
  }

  fun asNuSvr cfg : MlPipe.regressor_spec = {
    name = "NuSvr",
    fit = fn (x, y, _) =>
      let
        val m = fitNuSvr cfg (x, y)
      in
        {
          name = "NuSvr",
          predict = predictNuSvr m
        }
      end
  }

  fun asLinearSvc (cfg : linear_config) : MlPipe.classifier_spec = {
    name = "LinearSvc",
    fit = fn (x, y, _) =>
      let
        val m = fitLinearSvc cfg (MlMatrix.Dense x, y)
      in
        {
          name = "LinearSvc",
          classes = #classes m,
          predict = fn xIn => predictLinearSvc m (MlMatrix.Dense xIn),
          predictProba = NONE,
          decisionFunction = SOME (fn xIn => decisionFunctionLinearSvc m (MlMatrix.Dense xIn))
        }
      end
  }

  fun asLinearSvr cfg : MlPipe.regressor_spec = {
    name = "LinearSvr",
    fit = fn (x, y, _) =>
      let
        val m = fitLinearSvr cfg (MlMatrix.Dense x, y)
      in
        {
          name = "LinearSvr",
          predict = fn xIn => predictLinearSvr m (MlMatrix.Dense xIn)
        }
      end
  }

  fun asOneClassSvm cfg : MlPipe.anomaly_spec = {
    name = "OneClassSvm",
    fit = fn x =>
      let
        val m = fitOneClassSvm cfg x
      in
        {
          name = "OneClassSvm",
          decisionFunction = decisionFunctionOneClass m,
          predict = predictOneClass m
        }
      end
  }
end
