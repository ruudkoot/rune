(* Penalized spline Generalized Additive Models (`GAM`): P-splines, cubic
   regression splines, natural cubic splines, thin-plate regression splines,
   2D tensor-product smooths, PIRLS, and GCV/UBRE/REML smoothing selection.

   Implements: GAM *)
structure Gam :> GAM =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure L = Lapack
  structure B = Blas

  datatype criterion =
      CritGcv
    | CritUbre
    | CritReml

  datatype smooth_spec =
      Bspline of {
        name : string,
        x : Tensor.f64,
        k : int,
        degree : int,
        penaltyOrder : int
      }
    | Cubic of {
        name : string,
        x : Tensor.f64,
        k : int
      }
    | Natural of {
        name : string,
        x : Tensor.f64,
        k : int
      }
    | ThinPlate of {
        name : string,
        x : Tensor.f64,
        k : int,
        m : int option
      }
    | TensorProd of {
        name : string,
        x1 : Tensor.f64,
        x2 : Tensor.f64,
        k1 : int,
        k2 : int
      }

  datatype predict_smooth =
      PredVec of Tensor.f64
    | PredPair of Tensor.f64 * Tensor.f64

  type smooth_row = {
    name : string,
    edf : real,
    refDf : real,
    stat : real,
    pValue : real,
    lambda : real vector
  }

  datatype eff_link = datatype StatsInternal.eff_link

  type smooth_built = {
    name : string,
    colStart : int,
    colCount : int,
    penalties : RealVector.vector list,
    penRoots : (int * RealVector.vector) list,
    penRank : int,
    ldetBase : real,
    penRangeU : RealVector.vector option,
    penSubMats : RealVector.vector list,
    penSubRoots : (int * RealVector.vector) list,
    evalBasis : predict_smooth -> RealVector.vector * int
  }

  type gam_fit = {
    family : Glm.family,
    effLink : eff_link,
    n : int,
    nEff : int,
    pParam : int,
    pTotal : int,
    nullSpaceDim : int,
    paramNames : string vector,
    hasAutoIntercept : bool,
    xFull : RealVector.vector,
    y : RealVector.vector,
    weights : RealVector.vector option,
    offset : RealVector.vector option,
    smooths : smooth_built list,
    beta : RealVector.vector,
    aliasedParam : bool vector,
    vb : RealVector.vector,
    fMat : RealVector.vector,
    mu : RealVector.vector,
    eta : RealVector.vector,
    lambdas : real vector,
    theta : real option,
    scale : real,
    edf : real,
    dfResid : real,
    deviance : real,
    nullDeviance : real,
    pearsonChi2 : real,
    gcv : real,
    ubre : real,
    reml : real,
    logLik : real,
    aic : real,
    bic : real,
    iterations : int,
    converged : bool,
    alpha : real
  }

  val lim = StatsLimits.default
  val nan = 0.0 / 0.0
  val ln2Pi = Math.ln (2.0 * Math.pi)
  val invSqrt2Pi = 1.0 / Math.sqrt (2.0 * Math.pi)
  val sqrt2 = Math.sqrt 2.0
  val sqrt2OverPi = Math.sqrt (2.0 / Math.pi)
  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}

  val translateBoundary = StatsInternal.translateBoundary

  val safeExp = StatsInternal.safeExp
  val clamp = StatsInternal.clamp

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

  fun check1D (name : string, t : T.f64) : int * RealVector.vector =
    case T.shape t of
      [n] =>
        let val v = T.toRealVector t
        in checkFiniteVec (name, v); (n, v) end
    | [n, 1] =>
        let val v = T.toRealVector (T.contiguous t)
        in checkFiniteVec (name, v); (n, v) end
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ " must be a 1-D [n] tensor")

  fun check2DOr1D (name : string, t : T.f64) : int * int * RealVector.vector =
    case T.shape t of
      [n] =>
        let val v = T.toRealVector t
        in checkFiniteVec (name, v); (n, 1, v) end
    | [n, d] =>
        let val v = T.toRealVector (T.contiguous t)
        in checkFiniteVec (name, v); (n, d, v) end
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ " must be a 1-D [n] or 2-D [n, d] tensor")

  (* ---- Sorting, Deduplication & Quantiles ---- *)

  fun sortRealVec (v : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length v
      val arr = Array.tabulate (n, fn i => RealVector.sub (v, i))
      fun qsort (lo, hi) =
        if lo >= hi then ()
        else
          let
            val piv = Array.sub (arr, lo + (hi - lo) div 2)
            fun part (i, j) =
              if i > j then (i, j)
              else
                let
                  fun incI k = if k <= hi andalso Array.sub (arr, k) < piv then incI (k + 1) else k
                  fun decJ k = if k >= lo andalso Array.sub (arr, k) > piv then decJ (k - 1) else k
                  val i' = incI i
                  val j' = decJ j
                in
                  if i' <= j' then
                    let val tmp = Array.sub (arr, i')
                    in
                      Array.update (arr, i', Array.sub (arr, j'));
                      Array.update (arr, j', tmp);
                      part (i' + 1, j' - 1)
                    end
                  else (i', j')
                end
            val (i', j') = part (lo, hi)
          in
            if lo < j' then qsort (lo, j') else ();
            if i' < hi then qsort (i', hi) else ()
          end
      val () = if n > 1 then qsort (0, n - 1) else ()
    in
      RealVector.tabulate (n, fn i => Array.sub (arr, i))
    end

  fun uniqueSorted (v : RealVector.vector) : RealVector.vector =
    let
      val s = sortRealVec v
      val n = RealVector.length s
    in
      if n = 0 then s
      else
        let
          val x0 = RealVector.sub (s, 0)
          val xLast = RealVector.sub (s, n - 1)
          val span = Real.abs (xLast - x0)
          val tol = if span > 0.0 then 1.0e~12 * span else 0.0
          fun collect (i, prev, acc) =
            if i >= n then List.rev acc
            else
              let val xi = RealVector.sub (s, i)
              in
                if xi - prev > tol then collect (i + 1, xi, xi :: acc)
                else collect (i + 1, prev, acc)
              end
        in
          RealVector.fromList (collect (1, x0, [x0]))
        end
    end

  fun sortedQuantileKnots (uVals : RealVector.vector, k : int) : RealVector.vector =
    let
      val nu = RealVector.length uVals
    in
      if nu = k then uVals
      else
        RealVector.tabulate (k, fn j =>
          if j = 0 then RealVector.sub (uVals, 0)
          else if j = k - 1 then RealVector.sub (uVals, nu - 1)
          else StatsInternal.quantileSortedR7 (uVals, Real.fromInt j / Real.fromInt (k - 1)))
    end

  (* ---- Linear Algebra Helpers ---- *)

  fun matMulVec (r : int, c : int, a : RealVector.vector, k : int, b : RealVector.vector) : RealVector.vector =
    if r = 0 orelse c = 0 orelse k = 0 then
      RealVector.tabulate (r * k, fn _ => 0.0)
    else
      let
        val aT = T.fromRealVector ([r, c], a)
        val bT = T.fromRealVector ([c, k], b)
      in
        T.toRealVector (B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0,
                                a = aT, b = bT, beta = 0.0, c = NONE})
      end

  fun symMatVec (p : int, m : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (p * p, fn idx =>
      let val i = idx div p val j = idx mod p
      in 0.5 * (RealVector.sub (m, i * p + j) + RealVector.sub (m, j * p + i)) end)

  (* Sum-to-zero centering nullspace Z of shape [q, q - 1] *)
  fun centeringNullspace (n : int, q : int, bRaw : RealVector.vector) : RealVector.vector =
    let
      val colSums = RealVector.tabulate (q, fn j =>
        let
          fun loop (i, acc) =
            if i >= n then acc
            else loop (i + 1, acc + RealVector.sub (bRaw, i * q + j))
        in loop (0, 0.0) end)
      val ct = T.fromRealVector ([q, 1], colSums)
      val {q = qMat, ...} = L.qr {mode = L.QrComplete} ct
      val zMat = T.slice (qMat, [T.All, T.Range {start = SOME 1, stop = NONE, step = SOME 1}])
    in
      T.toRealVector (T.contiguous zMat)
    end

  fun applyCenteringPenalty (q : int, z : RealVector.vector, sRaw : RealVector.vector) : RealVector.vector =
    let
      val qm1 = q - 1
      val zT = T.fromRealVector ([q, qm1], z)
      val sT = T.fromRealVector ([q, q], sRaw)
      val sz = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = sT, b = zT, beta = 0.0, c = NONE}
      val zsz = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = zT, b = sz, beta = 0.0, c = NONE}
    in
      symMatVec (qm1, T.toRealVector zsz)
    end

  fun factorPenaltyRoot (p : int, pm : RealVector.vector) : int * RealVector.vector =
    let
      val {values, vectors} = L.eigh {uplo = L.Lower} (T.fromRealVector ([p, p], symMatVec (p, pm)))
      val evs = T.toRealVector values
      val vecs = T.toRealVector vectors
      val maxEv = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 evs
      val tol = if maxEv > 0.0 then 1.0e~12 * maxEv else 0.0
      val posIdx =
        let
          fun collect (i, acc) =
            if i >= p then List.rev acc
            else if RealVector.sub (evs, i) > tol then collect (i + 1, i :: acc)
            else collect (i + 1, acc)
        in collect (0, []) end
      val rS = length posIdx
      val rsArr = RealArray.array (rS * p, 0.0)
      fun fillRs ([], _) = ()
        | fillRs (idx :: rest, row) =
            let
              val sEv = Math.sqrt (RealVector.sub (evs, idx))
              fun fillC col =
                if col >= p then ()
                else
                  (RealArray.update (rsArr, row * p + col, sEv * RealVector.sub (vecs, col * p + idx));
                   fillC (col + 1))
            in fillC 0; fillRs (rest, row + 1) end
      val () = fillRs (posIdx, 0)
    in
      (rS, RealArray.vector rsArr)
    end

  fun buildPenaltySubspace (p : int, pens : RealVector.vector list)
    : int * real * RealVector.vector option * RealVector.vector list * (int * RealVector.vector) list * (int * RealVector.vector) list =
    let
      val sSum = RealVector.tabulate (p * p, fn idx =>
        List.foldl (fn (pm, acc) => acc + RealVector.sub (pm, idx)) 0.0 pens)
      val {values, vectors} = L.eigh {uplo = L.Lower} (T.fromRealVector ([p, p], symMatVec (p, sSum)))
      val evs = T.toRealVector values
      val vecsV = T.toRealVector vectors
      val maxEv = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 evs
      val tol = if maxEv > 0.0 then 1.0e~10 * maxEv else 0.0
      val posIdx =
        let
          fun collect (i, acc) =
            if i >= p then List.rev acc
            else if RealVector.sub (evs, i) > tol then collect (i + 1, i :: acc)
            else collect (i + 1, acc)
        in collect (0, []) end
      val r = length posIdx
    in
      if r = 0 then
        (0, 0.0, NONE, [], List.map (fn _ => (0, RealVector.fromList [])) pens, [])
      else if length pens = 1 then
        let
          val ldetBase = List.foldl (fn (i, acc) => acc + Math.ln (RealVector.sub (evs, i))) 0.0 posIdx
          val rsArr = RealArray.array (r * p, 0.0)
          fun fillRs ([], _) = ()
            | fillRs (idx :: rest, row) =
                let
                  val sEv = Math.sqrt (RealVector.sub (evs, idx))
                  fun fillC col =
                    if col >= p then ()
                    else
                      (RealArray.update (rsArr, row * p + col, sEv * RealVector.sub (vecsV, col * p + idx));
                       fillC (col + 1))
                in fillC 0; fillRs (rest, row + 1) end
          val () = fillRs (posIdx, 0)
        in
          (r, ldetBase, NONE, [], [(r, RealArray.vector rsArr)], [])
        end
      else
        let
          val uPosArr = RealArray.array (p * r, 0.0)
          fun fillRow i =
            if i >= p then ()
            else
              let
                fun fillCol ([], _) = ()
                  | fillCol (idx :: rest, k) =
                      (RealArray.update (uPosArr, i * r + k, RealVector.sub (vecsV, i * p + idx));
                       fillCol (rest, k + 1))
              in fillCol (posIdx, 0); fillRow (i + 1) end
          val () = fillRow 0
          val uPosVec = RealArray.vector uPosArr
          val uPosT = T.fromRealVector ([p, r], uPosVec)
          val subMats = List.map (fn pm =>
            let
              val pT = T.fromRealVector ([p, p], pm)
              val pu = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = pT, b = uPosT, beta = 0.0, c = NONE}
              val upu = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = uPosT, b = pu, beta = 0.0, c = NONE}
            in
              symMatVec (r, T.toRealVector upu)
            end) pens
          val roots = List.map (fn pm => factorPenaltyRoot (p, pm)) pens
          val subRoots = List.map (fn sm => factorPenaltyRoot (r, sm)) subMats
        in
          (r, 0.0, SOME uPosVec, subMats, roots, subRoots)
        end
    end

  (* ---- Basis & Penalty Constructors ---- *)

  (* 1. B-spline P-spline basis & difference penalty *)
  fun buildBspline (name : string, xTen : T.f64, k : int, degree : int, penaltyOrder : int,
                    nExpected : int, colStart : int) : smooth_built * RealVector.vector =
    let
      val (n, xv) = check1D ("Bspline(" ^ name ^ ")", xTen)
      val () =
        if n <> nExpected then
          StatsError.fail (StatsError.ShapeMismatch, "smooth " ^ name ^ " length does not match y")
        else if degree < 1 then
          StatsError.fail (StatsError.InvalidConfig, "Bspline degree must be >= 1")
        else if degree > #maxOrder lim then
          StatsError.fail (StatsError.LimitExceeded, "Bspline degree exceeds maxOrder")
        else if penaltyOrder < 1 then
          StatsError.fail (StatsError.InvalidConfig, "Bspline penaltyOrder must be >= 1")
        else if penaltyOrder > #maxOrder lim then
          StatsError.fail (StatsError.LimitExceeded, "Bspline penaltyOrder exceeds maxOrder")
        else if k < degree + 1 then
          StatsError.fail (StatsError.InvalidConfig, "Bspline k must be >= degree + 1")
        else if k <= penaltyOrder then
          StatsError.fail (StatsError.InvalidConfig, "Bspline k must exceed penaltyOrder")
        else if k > #maxFeatures lim then
          StatsError.fail (StatsError.LimitExceeded, "Bspline k exceeds maxFeatures")
        else ()
      val xMin = RealVector.foldl Real.min Real.posInf xv
      val xMax = RealVector.foldl Real.max Real.negInf xv
      val () =
        if not (Real.isFinite (xMax - xMin)) orelse xMax <= xMin then
          StatsError.fail (StatsError.InsufficientData, "Bspline predictor " ^ name ^ " is constant or has infinite range")
        else ()
      val mInts = k - degree
      val h = (xMax - xMin) / Real.fromInt mInts
      val knots = Vector.tabulate (k + degree + 1, fn j =>
        xMin + Real.fromInt (j - degree) * h)
      val basisFn = Spline.bsplineBasis {knots = knots, degree = degree, extrap = Spline.ExtrapLinear}
      fun evalRaw (v : RealVector.vector) : RealVector.vector =
        let
          val m = RealVector.length v
          val arr = RealArray.array (m * k, 0.0)
          fun fillRow i =
            if i >= m then ()
            else
              let
                val rowV = basisFn (RealVector.sub (v, i))
                fun fillCol j =
                  if j >= k then ()
                  else (RealArray.update (arr, i * k + j, Vector.sub (rowV, j)); fillCol (j + 1))
              in fillCol 0; fillRow (i + 1) end
          val () = fillRow 0
        in
          RealArray.vector arr
        end
      val bRaw = evalRaw xv
      val z = centeringNullspace (n, k, bRaw)
      val colCount = k - 1
      val bCentered = matMulVec (n, k, bRaw, colCount, z)

      (* Build d-th difference matrix D_d of shape [(k - d), k] *)
      fun makeDiff (rows : int, cols : int, mat : RealVector.vector) : int * RealVector.vector =
        let
          val nextRows = rows - 1
          val dMat = RealVector.tabulate (nextRows * cols, fn idx =>
            let val r = idx div cols val c = idx mod cols
            in RealVector.sub (mat, (r + 1) * cols + c) - RealVector.sub (mat, r * cols + c) end)
        in
          (nextRows, dMat)
        end
      val eyeK = RealVector.tabulate (k * k, fn idx => if idx div k = idx mod k then 1.0 else 0.0)
      fun applyDiffs (ord, r, mVec) =
        if ord >= penaltyOrder then (r, mVec)
        else
          let val (r', m') = makeDiff (r, k, mVec)
          in applyDiffs (ord + 1, r', m') end
      val (dRows, dVec) = applyDiffs (0, k, eyeK)
      val dT = T.fromRealVector ([dRows, k], dVec)
      val sRaw = T.toRealVector (B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0,
                                         a = dT, b = dT, beta = 0.0, c = NONE})
      val sCentered = applyCenteringPenalty (k, z, sRaw)
      val (pRank, ldetBase, penRangeU, penSubMats, penRoots, penSubRoots) = buildPenaltySubspace (colCount, [sCentered])

      fun evalFn (ps : predict_smooth) : RealVector.vector * int =
        case ps of
          PredVec xNew =>
            let
              val (mNew, vNew) = check1D ("predict Bspline(" ^ name ^ ")", xNew)
              val rawNew = evalRaw vNew
            in
              (matMulVec (mNew, k, rawNew, colCount, z), mNew)
            end
        | PredPair _ =>
            StatsError.fail (StatsError.ShapeMismatch, "Bspline smooth " ^ name ^ " expects PredVec")
    in
      ({
        name = name,
        colStart = colStart,
        colCount = colCount,
        penalties = [sCentered],
        penRoots = penRoots,
        penRank = pRank,
        ldetBase = ldetBase,
        penRangeU = penRangeU,
        penSubMats = penSubMats,
        penSubRoots = penSubRoots,
        evalBasis = evalFn
      }, bCentered)
    end

  (* 2. Wood Cardinal Cubic Regression Splines (`mgcv` bs="cr") *)
  fun buildCubicRaw (name : string, xTen : T.f64, k : int, nExpected : int)
    : RealVector.vector * RealVector.vector * (RealVector.vector -> RealVector.vector) =
    let
      val (n, xv) = check1D ("Cubic(" ^ name ^ ")", xTen)
      val () =
        if n <> nExpected then
          StatsError.fail (StatsError.ShapeMismatch, "smooth " ^ name ^ " length does not match y")
        else if k < 3 then
          StatsError.fail (StatsError.InvalidConfig, "Cubic smooth k must be >= 3")
        else if k > #maxFeatures lim then
          StatsError.fail (StatsError.LimitExceeded, "Cubic smooth k exceeds maxFeatures")
        else ()
      val uVals = uniqueSorted xv
      val () =
        if RealVector.length uVals < k then
          StatsError.fail (StatsError.InsufficientData,
            "smooth " ^ name ^ " has fewer unique values than basis dimension k")
        else ()
      val x0Orig = RealVector.sub (uVals, 0)
      val xLastOrig = RealVector.sub (uVals, RealVector.length uVals - 1)
      val spanOrig = xLastOrig - x0Orig
      val () =
        if not (Real.isFinite spanOrig) orelse spanOrig <= 0.0 then
          StatsError.fail (StatsError.InsufficientData,
            "smooth " ^ name ^ " is constant or has infinite range")
        else ()
      val invSpanOrig = 1.0 / spanOrig
      val uNorm = RealVector.map (fn v => (v - x0Orig) * invSpanOrig) uVals
      val knots = sortedQuantileKnots (uNorm, k)
      val hs = RealVector.tabulate (k - 1, fn j => RealVector.sub (knots, j + 1) - RealVector.sub (knots, j))
      val km2 = k - 2
      (* D matrix [(k-2), k] and tridiagonal B matrix [(k-2), (k-2)] *)
      val dArr = RealArray.array (km2 * k, 0.0)
      val () =
        let
          fun fill i =
            if i >= km2 then ()
            else
              let
                val h0 = RealVector.sub (hs, i)
                val h1 = RealVector.sub (hs, i + 1)
              in
                RealArray.update (dArr, i * k + i, 1.0 / h0);
                RealArray.update (dArr, i * k + i + 1, ~(1.0 / h0 + 1.0 / h1));
                RealArray.update (dArr, i * k + i + 2, 1.0 / h1);
                fill (i + 1)
              end
        in fill 0 end
      val dVec = RealArray.vector dArr
      val diagT = T.fromRealVector ([km2], RealVector.tabulate (km2, fn i =>
        (RealVector.sub (hs, i) + RealVector.sub (hs, i + 1)) / 3.0))
      val offT = T.fromRealVector ([km2 - 1], RealVector.tabulate (Int.max (0, km2 - 1), fn i =>
        RealVector.sub (hs, i + 1) / 6.0))
      val dT = T.fromRealVector ([km2, k], dVec)
      val fIntT =
        if km2 = 1 then
          let val d0 = RealVector.sub (T.toRealVector diagT, 0)
          in T.fromRealVector ([1, k], RealVector.map (fn v => v / d0) dVec) end
        else
          L.solveSpdTridiagonal {diag = diagT, offDiag = offT, rhs = dT}
      val fIntVec = T.toRealVector fIntT
      (* F matrix [k, k]: row 0 = 0, rows 1..k-2 = fIntVec, row k-1 = 0 *)
      val fVec = RealVector.tabulate (k * k, fn idx =>
        let val r = idx div k val c = idx mod k
        in if r = 0 orelse r = k - 1 then 0.0 else RealVector.sub (fIntVec, (r - 1) * k + c) end)
      (* Penalty S = D^T B^{-1} D = D^T F_int *)
      val sT = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = dT, b = fIntT, beta = 0.0, c = NONE}
      val sRaw = symMatVec (k, T.toRealVector sT)

      fun findSeg xi =
        let
          fun loop j =
            if j >= k - 2 then k - 2
            else if xi <= RealVector.sub (knots, j + 1) then j
            else loop (j + 1)
        in loop 0 end

      fun evalRaw (v : RealVector.vector) : RealVector.vector =
        let
          val m = RealVector.length v
          val arr = RealArray.array (m * k, 0.0)
          val x0 = RealVector.sub (knots, 0)
          val xLast = RealVector.sub (knots, k - 1)
          val h0 = RealVector.sub (hs, 0)
          val hLast = RealVector.sub (hs, k - 2)
          fun fillRow i =
            if i >= m then ()
            else
              let
                val xi = (RealVector.sub (v, i) - x0Orig) * invSpanOrig
                val rowOff = i * k
              in
                if xi < x0 then
                  let
                    val dx = xi - x0
                    fun upd col =
                      if col >= k then ()
                      else
                        let
                          val bVal = if col = 0 then 1.0 else 0.0
                          val slope =
                            (if col = 1 then 1.0 else 0.0) / h0
                            - (if col = 0 then 1.0 else 0.0) / h0
                            - (h0 / 6.0) * RealVector.sub (fVec, 1 * k + col)
                        in
                          RealArray.update (arr, rowOff + col, bVal + dx * slope);
                          upd (col + 1)
                        end
                  in upd 0 end
                else if xi > xLast then
                  let
                    val dx = xi - xLast
                    fun upd col =
                      if col >= k then ()
                      else
                        let
                          val bVal = if col = k - 1 then 1.0 else 0.0
                          val slope =
                            (if col = k - 1 then 1.0 else 0.0) / hLast
                            - (if col = k - 2 then 1.0 else 0.0) / hLast
                            + (hLast / 6.0) * RealVector.sub (fVec, (k - 2) * k + col)
                        in
                          RealArray.update (arr, rowOff + col, bVal + dx * slope);
                          upd (col + 1)
                        end
                  in upd 0 end
                else
                  let
                    val j = findSeg xi
                    val hj = RealVector.sub (hs, j)
                    val xj = RealVector.sub (knots, j)
                    val xjp1 = RealVector.sub (knots, j + 1)
                    val ajm = (xjp1 - xi) / hj
                    val ajp = (xi - xj) / hj
                    val cjm = ((xjp1 - xi) * (xjp1 - xi) * (xjp1 - xi) / hj - hj * (xjp1 - xi)) / 6.0
                    val cjp = ((xi - xj) * (xi - xj) * (xi - xj) / hj - hj * (xi - xj)) / 6.0
                    fun upd col =
                      if col >= k then ()
                      else
                        let
                          val t1 = if col = j then ajm else 0.0
                          val t2 = if col = j + 1 then ajp else 0.0
                          val vVal = t1 + t2 + cjm * RealVector.sub (fVec, j * k + col)
                                     + cjp * RealVector.sub (fVec, (j + 1) * k + col)
                        in
                          RealArray.update (arr, rowOff + col, vVal);
                          upd (col + 1)
                        end
                  in upd 0 end;
                fillRow (i + 1)
              end
          val () = fillRow 0
        in
          RealArray.vector arr
        end
    in
      (evalRaw xv, sRaw, evalRaw)
    end

  fun buildCubic (name : string, xTen : T.f64, k : int, nExpected : int, colStart : int)
    : smooth_built * RealVector.vector =
    let
      val (bRaw, sRaw, evalRaw) = buildCubicRaw (name, xTen, k, nExpected)
      val z = centeringNullspace (nExpected, k, bRaw)
      val colCount = k - 1
      val bCentered = matMulVec (nExpected, k, bRaw, colCount, z)
      val sCentered = applyCenteringPenalty (k, z, sRaw)
      val (pRank, ldetBase, penRangeU, penSubMats, penRoots, penSubRoots) = buildPenaltySubspace (colCount, [sCentered])
      fun evalFn (ps : predict_smooth) : RealVector.vector * int =
        case ps of
          PredVec xNew =>
            let
              val (mNew, vNew) = check1D ("predict Cubic(" ^ name ^ ")", xNew)
              val rawNew = evalRaw vNew
            in
              (matMulVec (mNew, k, rawNew, colCount, z), mNew)
            end
        | PredPair _ =>
            StatsError.fail (StatsError.ShapeMismatch, "Cubic smooth " ^ name ^ " expects PredVec")
    in
      ({
        name = name,
        colStart = colStart,
        colCount = colCount,
        penalties = [sCentered],
        penRoots = penRoots,
        penRank = pRank,
        ldetBase = ldetBase,
        penRangeU = penRangeU,
        penSubMats = penSubMats,
        penSubRoots = penSubRoots,
        evalBasis = evalFn
      }, bCentered)
    end

  (* 3. Natural Cubic Splines (Truncated-Power Basis + Exact Second-Deriv Penalty) *)
  fun buildNatural (name : string, xTen : T.f64, k : int, nExpected : int, colStart : int)
    : smooth_built * RealVector.vector =
    let
      val (n, xv) = check1D ("Natural(" ^ name ^ ")", xTen)
      val () =
        if n <> nExpected then
          StatsError.fail (StatsError.ShapeMismatch, "smooth " ^ name ^ " length does not match y")
        else if k < 3 then
          StatsError.fail (StatsError.InvalidConfig, "Natural smooth k must be >= 3")
        else if k > #maxFeatures lim then
          StatsError.fail (StatsError.LimitExceeded, "Natural smooth k exceeds maxFeatures")
        else ()
      val uVals = uniqueSorted xv
      val () =
        if RealVector.length uVals < k then
          StatsError.fail (StatsError.InsufficientData,
            "smooth " ^ name ^ " has fewer unique values than basis dimension k")
        else ()
      val x0Orig = RealVector.sub (uVals, 0)
      val xLastOrig = RealVector.sub (uVals, RealVector.length uVals - 1)
      val spanOrig = xLastOrig - x0Orig
      val () =
        if not (Real.isFinite spanOrig) orelse spanOrig <= 0.0 then
          StatsError.fail (StatsError.InsufficientData,
            "smooth " ^ name ^ " is constant or has infinite range")
        else ()
      val invSpanOrig = 1.0 / spanOrig
      val uNorm = RealVector.map (fn v => (v - x0Orig) * invSpanOrig) uVals
      val knots = sortedQuantileKnots (uNorm, k)
      val x0 = RealVector.sub (knots, 0)
      val xLast = RealVector.sub (knots, k - 1)
      val km1 = k - 1
      val tKm2 = RealVector.sub (knots, k - 2)

      fun posCube d = if d > 0.0 then d * d * d else 0.0
      fun dVal (j, u) =
        let val denom = xLast - RealVector.sub (knots, j)
        in (posCube (u - RealVector.sub (knots, j)) - posCube (u - xLast)) / denom end
      fun dSecondDeriv (j, u) =
        let
          val denom = xLast - RealVector.sub (knots, j)
          val t1 = Real.max (0.0, u - RealVector.sub (knots, j))
          val t2 = Real.max (0.0, u - xLast)
        in 6.0 * (t1 - t2) / denom end

      fun evalRaw (v : RealVector.vector) : RealVector.vector =
        let
          val m = RealVector.length v
          val arr = RealArray.array (m * k, 0.0)
          fun fillRow i =
            if i >= m then ()
            else
              let
                val ui = (RealVector.sub (v, i) - x0Orig) * invSpanOrig
                val rowOff = i * k
              in
                RealArray.update (arr, rowOff, 1.0);
                RealArray.update (arr, rowOff + 1, ui - x0);
                if ui >= xLast then
                  (* Exact algebraic simplification of d_j(u) - d_{k-2}(u) for u >= xLast,
                     avoiding cubic cancellation in (u - t_j)^3 - (u - xLast)^3. *)
                  let
                    fun fillExt j =
                      if j >= k - 2 then ()
                      else
                        let
                          val tj = RealVector.sub (knots, j)
                          val vExt = (tKm2 - tj) * (3.0 * ui - (tj + tKm2 + xLast))
                        in
                          RealArray.update (arr, rowOff + j + 2, vExt);
                          fillExt (j + 1)
                        end
                  in fillExt 0 end
                else
                  let
                    val dLast = dVal (k - 2, ui)
                    fun fillJ j =
                      if j >= k - 2 then ()
                      else
                        (RealArray.update (arr, rowOff + j + 2, dVal (j, ui) - dLast);
                         fillJ (j + 1))
                  in fillJ 0 end;
                fillRow (i + 1)
              end
          val () = fillRow 0
        in
          RealArray.vector arr
        end

      (* Exact 2-point Gauss-Legendre integration of N''(x)^T N''(x) over [x0, xLast] *)
      val sArr = RealArray.array (k * k, 0.0)
      val invSqrt3 = 1.0 / Math.sqrt 3.0
      val () =
        let
          fun addPoint (xq, wq) =
            let
              val d2Last = dSecondDeriv (k - 2, xq)
              val row = RealVector.tabulate (k, fn j =>
                if j < 2 then 0.0 else dSecondDeriv (j - 2, xq) - d2Last)
              fun loopA a =
                if a >= k then ()
                else
                  let
                    val ra = RealVector.sub (row, a)
                    fun loopB b =
                      if b >= k then ()
                      else
                        (RealArray.update (sArr, a * k + b,
                           RealArray.sub (sArr, a * k + b) + wq * ra * RealVector.sub (row, b));
                         loopB (b + 1))
                  in loopB 0; loopA (a + 1) end
            in
              loopA 0
            end
          fun intSeg seg =
            if seg >= km1 then ()
            else
              let
                val a = RealVector.sub (knots, seg)
                val b = RealVector.sub (knots, seg + 1)
                val mid = 0.5 * (a + b)
                val half = 0.5 * (b - a)
              in
                addPoint (mid - half * invSqrt3, half);
                addPoint (mid + half * invSqrt3, half);
                intSeg (seg + 1)
              end
        in
          intSeg 0
        end

      val bRaw = evalRaw xv
      val z = centeringNullspace (n, k, bRaw)
      val colCount = k - 1
      val bCentered = matMulVec (n, k, bRaw, colCount, z)
      val sCentered = applyCenteringPenalty (k, z, symMatVec (k, RealArray.vector sArr))
      val (pRank, ldetBase, penRangeU, penSubMats, penRoots, penSubRoots) = buildPenaltySubspace (colCount, [sCentered])

      fun evalFn (ps : predict_smooth) : RealVector.vector * int =
        case ps of
          PredVec xNew =>
            let
              val (mNew, vNew) = check1D ("predict Natural(" ^ name ^ ")", xNew)
              val rawNew = evalRaw vNew
            in
              (matMulVec (mNew, k, rawNew, colCount, z), mNew)
            end
        | PredPair _ =>
            StatsError.fail (StatsError.ShapeMismatch, "Natural smooth " ^ name ^ " expects PredVec")
    in
      ({
        name = name,
        colStart = colStart,
        colCount = colCount,
        penalties = [sCentered],
        penRoots = penRoots,
        penRank = pRank,
        ldetBase = ldetBase,
        penRangeU = penRangeU,
        penSubMats = penSubMats,
        penSubRoots = penSubRoots,
        evalBasis = evalFn
      }, bCentered)
    end

  (* 4. Wood (2003) Thin-Plate Regression Splines (TPRS) *)
  fun binomIntInf (n : int, k : int) : IntInf.int =
    let
      val kk = Int.min (k, n - k)
      fun loop (i, acc) =
        if i > kk then acc
        else loop (i + 1, IntInf.div (IntInf.* (acc, IntInf.fromInt (n - kk + i)), IntInf.fromInt i))
    in
      if kk < 0 then IntInf.fromInt 0 else loop (1, IntInf.fromInt 1)
    end

  fun genMonomialExponents (d : int, maxDeg : int) : int list list =
    if d = 1 then
      List.tabulate (maxDeg, fn a => [a])
    else
      let
        fun loop a =
          if a >= maxDeg then []
          else
            let val rest = genMonomialExponents (d - 1, maxDeg - a)
            in List.map (fn r => a :: r) rest @ loop (a + 1) end
      in
        loop 0
      end

  fun tpsKernel (m : int, d : int, r : real) : real =
    if r <= 0.0 then 0.0
    else
      let
        val twoMMinusD = 2 * m - d
        fun fact n =
          let fun f (i, acc) = if i > n then acc else f (i + 1, acc * Real.fromInt i)
          in f (2, 1.0) end
      in
        if m <= 15 then
          let
            val piPow = Math.pow (Math.pi, 0.5 * Real.fromInt d)
            val pow2 = Math.pow (2.0, Real.fromInt (2 * m))
          in
            if d mod 2 = 0 then
              let
                val halfD = d div 2
                val sgn = if (m + 1 + halfD) mod 2 = 0 then 1.0 else ~1.0
                val denom = (0.5 * pow2) * piPow * fact (m - 1) * fact (m - halfD)
              in
                (sgn / denom) * Math.pow (r, Real.fromInt twoMMinusD) * Math.ln r
              end
            else
              let
                val gammaVal = Special.gamma (0.5 * Real.fromInt d - Real.fromInt m)
                val denom = pow2 * piPow * fact (m - 1)
              in
                (gammaVal / denom) * Math.pow (r, Real.fromInt twoMMinusD)
              end
          end
        else if d mod 2 = 0 then
          let
            val halfD = d div 2
            val sgn = if (m + 1 + halfD) mod 2 = 0 then 1.0 else ~1.0
            val logDenom = Real.fromInt (2 * m - 1) * Math.ln 2.0
                           + 0.5 * Real.fromInt d * Math.ln Math.pi
                           + Special.lgamma (Real.fromInt m)
                           + Special.lgamma (Real.fromInt (m - halfD + 1))
          in
            sgn * Math.exp (~logDenom + Real.fromInt twoMMinusD * Math.ln r) * Math.ln r
          end
        else
          let
            val z = 0.5 * Real.fromInt d - Real.fromInt m
            val (sgnG, logAbsG) =
              let
                val nSteps = Real.floor (1.0 - z)
                val sgn = if nSteps mod 2 = 0 then 1.0 else ~1.0
                (* Reflection: |Gamma(z)| = pi / (|sin(pi*z)| * Gamma(1 - z)) = pi / Gamma(1 - z) for half-integers *)
              in (sgn, Math.ln Math.pi - Special.lgamma (1.0 - z)) end
            val logDenom = Real.fromInt (2 * m) * Math.ln 2.0
                           + 0.5 * Real.fromInt d * Math.ln Math.pi
                           + Special.lgamma (Real.fromInt m)
          in
            sgnG * Math.exp (logAbsG - logDenom + Real.fromInt twoMMinusD * Math.ln r)
          end
      end

  fun buildThinPlate (name : string, xTen : T.f64, k : int, mOpt : int option,
                      nExpected : int, colStart : int) : smooth_built * RealVector.vector =
    let
      val (n, d, xv) = check2DOr1D ("ThinPlate(" ^ name ^ ")", xTen)
      val () =
        if n <> nExpected then
          StatsError.fail (StatsError.ShapeMismatch, "ThinPlate " ^ name ^ " row count does not match y")
        else if d < 1 then
          StatsError.fail (StatsError.ShapeMismatch, "ThinPlate " ^ name ^ " must have >= 1 column")
        else if d > #maxFeatures lim then
          StatsError.fail (StatsError.LimitExceeded, "ThinPlate dimension d exceeds maxFeatures")
        else if k > #maxFeatures lim then
          StatsError.fail (StatsError.LimitExceeded, "ThinPlate k exceeds maxFeatures")
        else ()
      val mVal =
        case mOpt of
          NONE => Int.max (2, d div 2 + 1)
        | SOME mv =>
            if mv < 1 orelse 2 * mv <= d then
              StatsError.fail (StatsError.InvalidConfig, "ThinPlate penalty order m must satisfy 2*m > d")
            else mv
      val () =
        if mVal > #maxOrder lim then
          StatsError.fail (StatsError.LimitExceeded, "ThinPlate penalty order m exceeds maxOrder")
        else ()
      (* Check combinatorial polynomial nullspace dimension C(d + m - 1, d) before enumerating *)
      val mNullInf = binomIntInf (d + mVal - 1, d)
      val () =
        if IntInf.>= (mNullInf, IntInf.fromInt k) then
          StatsError.fail (StatsError.InvalidConfig,
            "ThinPlate k (" ^ Int.toString k ^ ") must exceed polynomial nullspace dimension M (" ^ IntInf.toString mNullInf ^ ")")
        else ()
      val exps = genMonomialExponents (d, mVal)
      val mNull = length exps

      (* Deduplicate rows deterministically via lexicographic sort *)
      val order = Array.tabulate (n, fn i => i)
      fun cmpRows (i, j) =
        let
          fun loop c =
            if c >= d then 0
            else
              let
                val a = RealVector.sub (xv, i * d + c)
                val b = RealVector.sub (xv, j * d + c)
              in
                if a < b then ~1 else if a > b then 1 else loop (c + 1)
              end
        in loop 0 end
      fun sortOrder (lo, hi) =
        if hi - lo <= 1 then ()
        else
          let
            val mid = lo + (hi - lo) div 2
            val () = (sortOrder (lo, mid); sortOrder (mid, hi))
            val tmp = Array.array (hi - lo, 0)
            fun merge (i, j, kIdx) =
              if i >= mid andalso j >= hi then ()
              else if i >= mid then (Array.update (tmp, kIdx, Array.sub (order, j)); merge (i, j + 1, kIdx + 1))
              else if j >= hi then (Array.update (tmp, kIdx, Array.sub (order, i)); merge (i + 1, j, kIdx + 1))
              else
                let val oi = Array.sub (order, i) val oj = Array.sub (order, j)
                in
                  if cmpRows (oi, oj) <= 0 then (Array.update (tmp, kIdx, oi); merge (i + 1, j, kIdx + 1))
                  else (Array.update (tmp, kIdx, oj); merge (i, j + 1, kIdx + 1))
                end
            val () = merge (lo, mid, 0)
            fun cp i = if i >= hi - lo then () else (Array.update (order, lo + i, Array.sub (tmp, i)); cp (i + 1))
          in cp 0 end
      val () = sortOrder (0, n)

      val colSpan = RealVector.tabulate (d, fn c =>
        let
          fun mm (i, mn, mx) =
            if i >= n then Real.abs (mx - mn)
            else
              let val v = RealVector.sub (xv, i * d + c)
              in mm (i + 1, Real.min (mn, v), Real.max (mx, v)) end
        in mm (0, Real.posInf, Real.negInf) end)
      val colTol = RealVector.map (fn sp => if sp > 0.0 then 1.0e~12 * sp else 0.0) colSpan
      val xScale = RealVector.foldl Real.max 0.0 colSpan
      val invXScale = if xScale > 0.0 andalso Real.isFinite xScale then 1.0 / xScale else 1.0

      fun sameRow (i, j) =
        let
          fun chk c =
            if c >= d then true
            else if Real.abs (RealVector.sub (xv, i * d + c) - RealVector.sub (xv, j * d + c)) <= RealVector.sub (colTol, c) then chk (c + 1)
            else false
        in chk 0 end
      val uniqIdx =
        let
          fun collect (pos, prevRow, acc) =
            if pos >= n then List.rev acc
            else
              let val cur = Array.sub (order, pos)
              in
                if prevRow < 0 orelse not (sameRow (cur, prevRow)) then
                  collect (pos + 1, cur, cur :: acc)
                else collect (pos + 1, prevRow, acc)
              end
        in Vector.fromList (collect (0, ~1, [])) end
      val nUniq = Vector.length uniqIdx
      val () =
        if nUniq < k then
          StatsError.fail (StatsError.InsufficientData,
            "ThinPlate " ^ name ^ " has fewer unique rows than basis dimension k")
        else ()
      val maxKnots = 250
      val nu = Int.min (nUniq, maxKnots)
      val knotIndices =
        if nUniq <= maxKnots then uniqIdx
        else Vector.tabulate (nu, fn i =>
          Vector.sub (uniqIdx, (i * (nUniq - 1)) div (nu - 1)))
      val knotsRaw = RealVector.tabulate (nu * d, fn idx =>
        let val r = Vector.sub (knotIndices, idx div d) val c = idx mod d
        in RealVector.sub (xv, r * d + c) end)
      val xMean = RealVector.tabulate (d, fn c =>
        let
          fun sumR (r, acc) = if r >= nu then acc / Real.fromInt nu else sumR (r + 1, acc + RealVector.sub (knotsRaw, r * d + c))
        in sumR (0, 0.0) end)
      (* Isotropically normalize coordinates to O(1) for scale-invariant conditioning of E, T, and S *)
      fun normalizePts (pts : RealVector.vector, mPts : int) : RealVector.vector =
        RealVector.tabulate (mPts * d, fn idx =>
          let val c = idx mod d
          in (RealVector.sub (pts, idx) - RealVector.sub (xMean, c)) * invXScale end)
      val knots = normalizePts (knotsRaw, nu)

      (* Form E [nu, nu] *)
      val eArr = RealArray.array (nu * nu, 0.0)
      val () =
        let
          fun rowLoop i =
            if i >= nu then ()
            else
              let
                fun colLoop j =
                  if j >= nu then ()
                  else
                    let
                      fun distSq (c, acc) =
                        if c >= d then Math.sqrt acc
                        else
                          let val df = RealVector.sub (knots, i * d + c) - RealVector.sub (knots, j * d + c)
                          in distSq (c + 1, acc + df * df) end
                      val kv = tpsKernel (mVal, d, distSq (0, 0.0))
                    in
                      RealArray.update (eArr, i * nu + j, kv);
                      RealArray.update (eArr, j * nu + i, kv);
                      colLoop (j + 1)
                    end
              in colLoop (i + 1); rowLoop (i + 1) end
        in rowLoop 0 end
      val eTen = T.fromRealVector ([nu, nu], RealArray.vector eArr)
      val {values = eValsT, vectors = eVecsT} = L.eigh {uplo = L.Lower} eTen
      val eVals = T.toRealVector eValsT
      val eVecs = T.toRealVector eVecsT

      (* Pick k eigenvalues with largest magnitude *)
      val eigOrder = Array.tabulate (nu, fn i => i)
      fun sortEig (lo, hi) =
        if hi - lo <= 1 then ()
        else
          let
            val mid = lo + (hi - lo) div 2
            val () = (sortEig (lo, mid); sortEig (mid, hi))
            val tmp = Array.array (hi - lo, 0)
            fun merge (i, j, kIdx) =
              if i >= mid andalso j >= hi then ()
              else if i >= mid then (Array.update (tmp, kIdx, Array.sub (eigOrder, j)); merge (i, j + 1, kIdx + 1))
              else if j >= hi then (Array.update (tmp, kIdx, Array.sub (eigOrder, i)); merge (i + 1, j, kIdx + 1))
              else
                let val oi = Array.sub (eigOrder, i) val oj = Array.sub (eigOrder, j)
                in
                  if Real.abs (RealVector.sub (eVals, oi)) >= Real.abs (RealVector.sub (eVals, oj)) then
                    (Array.update (tmp, kIdx, oi); merge (i + 1, j, kIdx + 1))
                  else
                    (Array.update (tmp, kIdx, oj); merge (i, j + 1, kIdx + 1))
                end
            val () = merge (lo, mid, 0)
            fun cp i = if i >= hi - lo then () else (Array.update (eigOrder, lo + i, Array.sub (tmp, i)); cp (i + 1))
          in cp 0 end
      val () = sortEig (0, nu)
      val dk = RealVector.tabulate (k, fn j => RealVector.sub (eVals, Array.sub (eigOrder, j)))
      val uk = RealVector.tabulate (nu * k, fn idx =>
        let val r = idx div k val c = Array.sub (eigOrder, idx mod k)
        in RealVector.sub (eVecs, r * nu + c) end)

      fun evalMonomials (ptsNorm : RealVector.vector, mPts : int) : RealVector.vector =
        let
          val arr = RealArray.array (mPts * mNull, 0.0)
          fun rowLoop i =
            if i >= mPts then ()
            else
              let
                fun colLoop ([], _) = ()
                  | colLoop (expTuple :: rest, col) =
                      let
                        fun prod ([], _, acc) = acc
                          | prod (pw :: ps, c, acc) =
                              if pw = 0 then prod (ps, c + 1, acc)
                              else
                                let val dx = RealVector.sub (ptsNorm, i * d + c)
                                in prod (ps, c + 1, acc * Math.pow (dx, Real.fromInt pw)) end
                      in
                        RealArray.update (arr, i * mNull + col, prod (expTuple, 0, 1.0));
                        colLoop (rest, col + 1)
                      end
              in colLoop (exps, 0); rowLoop (i + 1) end
          val () = rowLoop 0
        in
          RealArray.vector arr
        end

      val tMat = evalMonomials (knots, nu)
      val ukT = T.fromRealVector ([nu, k], uk)
      val tTen = T.fromRealVector ([nu, mNull], tMat)
      val ukTt = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = ukT, b = tTen, beta = 0.0, c = NONE}
      val {q = qTt, ...} = L.qr {mode = L.QrComplete} ukTt
      val zT = T.contiguous (T.slice (qTt, [T.All, T.Range {start = SOME mNull, stop = NONE, step = SOME 1}]))
      val kw = k - mNull
      val uzTen = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = ukT, b = zT, beta = 0.0, c = NONE}
      val uzVec = T.toRealVector uzTen

      (* Wiggly penalty Z_T^T diag(D_k) Z_T *)
      val dkDiagZ = T.mul (T.fromRealVector ([k, 1], dk), zT)
      val sWigglyT = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = zT, b = dkDiagZ, beta = 0.0, c = NONE}
      val sWigglySym = symMatVec (kw, T.toRealVector sWigglyT)
      (* Clip tiny roundoff negative eigenvalues in wiggly block if any *)
      val sWigglyClean =
        let
          val {values, vectors} = L.eigh {uplo = L.Lower} (T.fromRealVector ([kw, kw], sWigglySym))
          val vs = T.toRealVector values
          val minEv = RealVector.foldl Real.min Real.posInf vs
        in
          if minEv >= 0.0 then sWigglySym
          else
            let
              val pos = RealVector.map (fn v => Real.max (0.0, v)) vs
              val scaled = T.mul (vectors, T.fromRealVector ([1, kw], pos))
            in
              symMatVec (kw, T.toRealVector (B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0,
                                                    a = scaled, b = vectors, beta = 0.0, c = NONE}))
            end
        end
      val sRaw = RealVector.tabulate (k * k, fn idx =>
        let val r = idx div k val c = idx mod k
        in if r < kw andalso c < kw then RealVector.sub (sWigglyClean, r * kw + c) else 0.0 end)

      fun evalRaw (pts : RealVector.vector, mPts : int) : RealVector.vector =
        let
          val ptsNorm = normalizePts (pts, mPts)
          val eNewArr = RealArray.array (mPts * nu, 0.0)
          fun rowLoop i =
            if i >= mPts then ()
            else
              let
                fun colLoop j =
                  if j >= nu then ()
                  else
                    let
                      fun distSq (c, acc) =
                        if c >= d then Math.sqrt acc
                        else
                          let val df = RealVector.sub (ptsNorm, i * d + c) - RealVector.sub (knots, j * d + c)
                          in distSq (c + 1, acc + df * df) end
                    in
                      RealArray.update (eNewArr, i * nu + j, tpsKernel (mVal, d, distSq (0, 0.0)));
                      colLoop (j + 1)
                    end
              in colLoop 0; rowLoop (i + 1) end
          val () = rowLoop 0
          val wPart = matMulVec (mPts, nu, RealArray.vector eNewArr, kw, uzVec)
          val pPart = evalMonomials (ptsNorm, mPts)
          val outArr = RealArray.array (mPts * k, 0.0)
          fun cp i =
            if i >= mPts then ()
            else
              let
                fun cpW j =
                  if j >= kw then ()
                  else (RealArray.update (outArr, i * k + j, RealVector.sub (wPart, i * kw + j)); cpW (j + 1))
                fun cpP j =
                  if j >= mNull then ()
                  else (RealArray.update (outArr, i * k + kw + j, RealVector.sub (pPart, i * mNull + j)); cpP (j + 1))
              in cpW 0; cpP 0; cp (i + 1) end
          val () = cp 0
        in
          RealArray.vector outArr
        end

      val bRaw = evalRaw (xv, n)
      val z = centeringNullspace (n, k, bRaw)
      val colCount = k - 1
      val bCentered = matMulVec (n, k, bRaw, colCount, z)
      val sCentered = applyCenteringPenalty (k, z, sRaw)
      val (pRank, ldetBase, penRangeU, penSubMats, penRoots, penSubRoots) = buildPenaltySubspace (colCount, [sCentered])

      fun evalFn (ps : predict_smooth) : RealVector.vector * int =
        let
          val (mNew, ptsNew) =
            case ps of
              PredVec xNew =>
                let
                  val (mn, dn, vn) = check2DOr1D ("predict ThinPlate(" ^ name ^ ")", xNew)
                  val () =
                    if dn <> d then
                      StatsError.fail (StatsError.ShapeMismatch,
                        "ThinPlate " ^ name ^ " dimension mismatch on predict")
                    else ()
                in (mn, vn) end
            | PredPair (x1, x2) =>
                if d <> 2 then
                  StatsError.fail (StatsError.ShapeMismatch,
                    "PredPair only supported for 2-D ThinPlate smooth " ^ name)
                else
                  let
                    val (m1, v1) = check1D ("predict ThinPlate(" ^ name ^ ") x1", x1)
                    val (m2, v2) = check1D ("predict ThinPlate(" ^ name ^ ") x2", x2)
                    val () =
                      if m1 <> m2 then
                        StatsError.fail (StatsError.ShapeMismatch, "PredPair vectors must have equal length")
                      else ()
                    val combined = RealVector.tabulate (m1 * 2, fn idx =>
                      if idx mod 2 = 0 then RealVector.sub (v1, idx div 2)
                      else RealVector.sub (v2, idx div 2))
                  in (m1, combined) end
          val rawNew = evalRaw (ptsNew, mNew)
        in
          (matMulVec (mNew, k, rawNew, colCount, z), mNew)
        end
    in
      ({
        name = name,
        colStart = colStart,
        colCount = colCount,
        penalties = [sCentered],
        penRoots = penRoots,
        penRank = pRank,
        ldetBase = ldetBase,
        penRangeU = penRangeU,
        penSubMats = penSubMats,
        penSubRoots = penSubRoots,
        evalBasis = evalFn
      }, bCentered)
    end

  (* 5. 2D Tensor-Product Smooth with Kronecker Sum Penalties (`mgcv::te`) *)
  fun buildTensorProd (name : string, x1Ten : T.f64, x2Ten : T.f64, k1 : int, k2 : int,
                       nExpected : int, colStart : int) : smooth_built * RealVector.vector =
    let
      val () =
        if k1 < 3 orelse k2 < 3 then
          StatsError.fail (StatsError.InvalidConfig, "TensorProd k1 and k2 must be >= 3")
        else if IntInf.> (IntInf.* (IntInf.fromInt k1, IntInf.fromInt k2), IntInf.fromInt (#maxFeatures lim)) then
          StatsError.fail (StatsError.LimitExceeded, "TensorProd k1 * k2 exceeds maxFeatures")
        else ()
      val (b1, s1, eval1) = buildCubicRaw (name ^ ".1", x1Ten, k1, nExpected)
      val (b2, s2, eval2) = buildCubicRaw (name ^ ".2", x2Ten, k2, nExpected)
      val k = k1 * k2
      fun rowKron (mRows : int, v1 : RealVector.vector, v2 : RealVector.vector) : RealVector.vector =
        let
          val arr = RealArray.array (mRows * k, 0.0)
          fun rowLoop i =
            if i >= mRows then ()
            else
              let
                fun l1 j1 =
                  if j1 >= k1 then ()
                  else
                    let
                      val a = RealVector.sub (v1, i * k1 + j1)
                      fun l2 j2 =
                        if j2 >= k2 then ()
                        else
                          (RealArray.update (arr, i * k + j1 * k2 + j2, a * RealVector.sub (v2, i * k2 + j2));
                           l2 (j2 + 1))
                    in l2 0; l1 (j1 + 1) end
              in l1 0; rowLoop (i + 1) end
          val () = rowLoop 0
        in
          RealArray.vector arr
        end
      val bRaw = rowKron (nExpected, b1, b2)
      (* Kronecker sum penalties: P1 = S1 kron I_k2, P2 = I_k1 kron S2 *)
      val p1Raw = RealVector.tabulate (k * k, fn idx =>
        let
          val r = idx div k val c = idx mod k
          val r1 = r div k2 val r2 = r mod k2
          val c1 = c div k2 val c2 = c mod k2
        in
          if r2 = c2 then RealVector.sub (s1, r1 * k1 + c1) else 0.0
        end)
      val p2Raw = RealVector.tabulate (k * k, fn idx =>
        let
          val r = idx div k val c = idx mod k
          val r1 = r div k2 val r2 = r mod k2
          val c1 = c div k2 val c2 = c mod k2
        in
          if r1 = c1 then RealVector.sub (s2, r2 * k2 + c2) else 0.0
        end)
      val z = centeringNullspace (nExpected, k, bRaw)
      val colCount = k - 1
      val bCentered = matMulVec (nExpected, k, bRaw, colCount, z)
      val p1C = applyCenteringPenalty (k, z, p1Raw)
      val p2C = applyCenteringPenalty (k, z, p2Raw)
      val (pRank, ldetBase, penRangeU, penSubMats, penRoots, penSubRoots) = buildPenaltySubspace (colCount, [p1C, p2C])

      fun evalFn (ps : predict_smooth) : RealVector.vector * int =
        case ps of
          PredPair (x1New, x2New) =>
            let
              val (m1, v1) = check1D ("predict TensorProd(" ^ name ^ ") x1", x1New)
              val (m2, v2) = check1D ("predict TensorProd(" ^ name ^ ") x2", x2New)
              val () =
                if m1 <> m2 then
                  StatsError.fail (StatsError.ShapeMismatch, "TensorProd predict x1 and x2 lengths do not match")
                else ()
              val rawNew = rowKron (m1, eval1 v1, eval2 v2)
            in
              (matMulVec (m1, k, rawNew, colCount, z), m1)
            end
        | PredVec _ =>
            StatsError.fail (StatsError.ShapeMismatch, "TensorProd smooth " ^ name ^ " expects PredPair")
    in
      ({
        name = name,
        colStart = colStart,
        colCount = colCount,
        penalties = [p1C, p2C],
        penRoots = penRoots,
        penRank = pRank,
        ldetBase = ldetBase,
        penRangeU = penRangeU,
        penSubMats = penSubMats,
        penSubRoots = penSubRoots,
        evalBasis = evalFn
      }, bCentered)
    end

  (* ---- Exponential-Dispersion GLM Family & Link Helpers ---- *)

  fun isUnitIntervalFamily (fam : Glm.family) : bool =
    case fam of
      Glm.FamBinomial => true
    | Glm.FamQuasiBinomial => true
    | _ => false

  fun isUnitIntervalLink (el : eff_link) : bool =
    case el of
      ELLogit => true
    | ELProbit => true
    | ELCloglog => true
    | ELCauchit => true
    | _ => false

  fun isKnownScaleFamily (fam : Glm.family) : bool =
    case fam of
      Glm.FamBinomial => true
    | Glm.FamPoisson => true
    | Glm.FamNegBin _ => true
    | _ => false

  fun isQuasiFamily (fam : Glm.family) : bool =
    case fam of
      Glm.FamQuasiBinomial => true
    | Glm.FamQuasiPoisson => true
    | _ => false

  fun resolveLink (fam : Glm.family, l : Glm.link) : eff_link =
    let
      val () =
        case fam of
          Glm.FamBeta => StatsError.fail (StatsError.UnsupportedOperation, "fitGam supports exponential-dispersion GLM families (FamBeta is not supported)")
        | Glm.FamZeroInflatedPoisson => StatsError.fail (StatsError.UnsupportedOperation, "fitGam supports exponential-dispersion GLM families (ZeroInflatedPoisson is not supported)")
        | Glm.FamZeroInflatedNegBin => StatsError.fail (StatsError.UnsupportedOperation, "fitGam supports exponential-dispersion GLM families (ZeroInflatedNegBin is not supported)")
        | Glm.FamHurdlePoisson => StatsError.fail (StatsError.UnsupportedOperation, "fitGam supports exponential-dispersion GLM families (HurdlePoisson is not supported)")
        | Glm.FamHurdleNegBin => StatsError.fail (StatsError.UnsupportedOperation, "fitGam supports exponential-dispersion GLM families (HurdleNegBin is not supported)")
        | _ => ()
      val el =
        case l of
          Glm.LinkCanonical =>
            (case fam of
               Glm.FamGaussian => ELIdentity
             | Glm.FamBinomial => ELLogit
             | Glm.FamQuasiBinomial => ELLogit
             | Glm.FamPoisson => ELLog
             | Glm.FamQuasiPoisson => ELLog
             | Glm.FamNegBin _ => ELLog
             | Glm.FamGamma => ELInverse
             | Glm.FamInverseGaussian => ELInverseSq
             | Glm.FamTweedie p => ELPower (1.0 - p)
             | _ => ELIdentity)
        | Glm.LinkIdentity => ELIdentity
        | Glm.LinkLog => ELLog
        | Glm.LinkLogit => ELLogit
        | Glm.LinkProbit => ELProbit
        | Glm.LinkCloglog => ELCloglog
        | Glm.LinkCauchit => ELCauchit
        | Glm.LinkInverse => ELInverse
        | Glm.LinkInverseSq => ELInverseSq
        | Glm.LinkSqrt => ELSqrt
        | Glm.LinkPower q =>
            if not (Real.isFinite q) then
              StatsError.fail (StatsError.InvalidConfig, "LinkPower exponent must be finite")
            else if Real.abs q < 1.0e~12 then ELLog
            else ELPower q
      val () =
        case el of
          ELLogit => if not (isUnitIntervalFamily fam) then StatsError.fail (StatsError.InvalidConfig, "LinkLogit requires Binomial or QuasiBinomial") else ()
        | ELProbit => if not (isUnitIntervalFamily fam) then StatsError.fail (StatsError.InvalidConfig, "LinkProbit requires Binomial or QuasiBinomial") else ()
        | ELCloglog => if not (isUnitIntervalFamily fam) then StatsError.fail (StatsError.InvalidConfig, "LinkCloglog requires Binomial or QuasiBinomial") else ()
        | ELCauchit => if not (isUnitIntervalFamily fam) then StatsError.fail (StatsError.InvalidConfig, "LinkCauchit requires Binomial or QuasiBinomial") else ()
        | _ => ()
    in
      el
    end

  val linkEta = StatsInternal.linkEta
  val linkInv = StatsInternal.linkInv
  val linkDeriv = StatsInternal.linkDeriv

  fun validMu (fam : Glm.family, mu : real) : bool =
    Real.isFinite mu andalso
    (case fam of
       Glm.FamGaussian => true
     | Glm.FamBinomial => mu > 0.0 andalso mu < 1.0
     | Glm.FamQuasiBinomial => mu > 0.0 andalso mu < 1.0
     | _ => mu > 0.0)

  fun varianceFn (fam : Glm.family, mu : real) : real =
    case fam of
      Glm.FamGaussian => 1.0
    | Glm.FamBinomial => Real.max (1.0e~30, mu * (1.0 - mu))
    | Glm.FamQuasiBinomial => Real.max (1.0e~30, mu * (1.0 - mu))
    | Glm.FamPoisson => Real.max (1.0e~30, mu)
    | Glm.FamQuasiPoisson => Real.max (1.0e~30, mu)
    | Glm.FamNegBin (SOME th) => Real.max (1.0e~30, mu + mu * mu / th)
    | Glm.FamNegBin NONE => Real.max (1.0e~30, mu)
    | Glm.FamGamma => Real.max (1.0e~30, mu * mu)
    | Glm.FamInverseGaussian => Real.max (1.0e~30, mu * mu * mu)
    | Glm.FamTweedie p => Real.max (1.0e~30, Math.pow (mu, p))
    | _ => 1.0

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
          val p = clamp (1.0e~300, 1.0 - 2.220446049250313e~16, Option.getOpt (linkInv (el, eta), 0.5))
          val q = 1.0 - p
          val dmu = linkDeriv (el, eta, p)
        in
          {mu = p, oneMinusMu = q, logMu = Math.ln p, log1mMu = Math.ln q,
           dmu = dmu, ratio = dmu / Real.max (1.0e~300, p * q)}
        end

  fun unitDeviance (fam : Glm.family, y : real, mu : real) : real =
    case fam of
      Glm.FamGaussian => let val d = y - mu in d * d end
    | Glm.FamBinomial =>
        let
          val p = clamp (0.0, 1.0, y)
          val t1 = if p <= 0.0 then 0.0 else p * Math.ln (p / mu)
          val t2 = if p >= 1.0 then 0.0 else (1.0 - p) * Math.ln ((1.0 - p) / (1.0 - mu))
        in Real.max (0.0, 2.0 * (t1 + t2)) end
    | Glm.FamQuasiBinomial =>
        let
          val p = clamp (0.0, 1.0, y)
          val t1 = if p <= 0.0 then 0.0 else p * Math.ln (p / mu)
          val t2 = if p >= 1.0 then 0.0 else (1.0 - p) * Math.ln ((1.0 - p) / (1.0 - mu))
        in Real.max (0.0, 2.0 * (t1 + t2)) end
    | Glm.FamPoisson =>
        let val t1 = if y <= 0.0 then 0.0 else y * Math.ln (y / mu)
        in Real.max (0.0, 2.0 * (t1 - (y - mu))) end
    | Glm.FamQuasiPoisson =>
        let val t1 = if y <= 0.0 then 0.0 else y * Math.ln (y / mu)
        in Real.max (0.0, 2.0 * (t1 - (y - mu))) end
    | Glm.FamNegBin (SOME th) =>
        let
          val t1 = if y <= 0.0 then 0.0 else y * Math.ln (y / mu)
          val t2 =
            if y >= mu then (y + th) * Special.log1p ((y - mu) / (mu + th))
            else ~((y + th) * Special.log1p ((mu - y) / (y + th)))
        in Real.max (0.0, 2.0 * (t1 - t2)) end
    | Glm.FamGamma =>
        let val d = (y - mu) / mu
        in Real.max (0.0, 2.0 * (d - Special.log1p d)) end
    | Glm.FamInverseGaussian => let val d = y - mu in Real.max (0.0, (d * d) / (mu * mu * y)) end
    | Glm.FamTweedie p =>
        let
          val t1 = if y <= 0.0 then 0.0 else Math.pow (y, 2.0 - p) / ((1.0 - p) * (2.0 - p))
          val t2 = if y <= 0.0 then 0.0 else y * Math.pow (mu, 1.0 - p) / (1.0 - p)
          val t3 = Math.pow (mu, 2.0 - p) / (2.0 - p)
        in Real.max (0.0, 2.0 * (t1 - t2 + t3)) end
    | _ => 0.0

  fun unitDevianceEta (fam : Glm.family, el : eff_link, y : real, eta : real, mu : real) : real =
    if isUnitIntervalFamily fam then
      let
        val p = clamp (0.0, 1.0, y)
        val b = binomialEval (el, eta)
        val t1 = if p <= 0.0 then 0.0 else p * (Math.ln p - #logMu b)
        val t2 = if p >= 1.0 then 0.0 else (1.0 - p) * (Math.ln (1.0 - p) - #log1mMu b)
      in
        Real.max (0.0, 2.0 * (t1 + t2))
      end
    else unitDeviance (fam, y, mu)

  fun initMuVector (fam : Glm.family, n : int, y : RealVector.vector) : RealVector.vector =
    case fam of
      Glm.FamGaussian => y
    | Glm.FamBinomial => RealVector.map (fn yi => clamp (1.0e~4, 1.0 - 1.0e~4, 0.5 * (yi + 0.5))) y
    | Glm.FamQuasiBinomial => RealVector.map (fn yi => clamp (1.0e~4, 1.0 - 1.0e~4, 0.5 * (yi + 0.5))) y
    | _ =>
        let val yMean = RealVector.foldl op + 0.0 y / Real.fromInt n
            val floorVal = Real.max (0.1, 0.1 * yMean)
        in RealVector.map (fn yi => Real.max (yi, floorVal)) y end

  (* ---- Penalized Weighted Least Squares & PIRLS Engine ---- *)

  type pen_wls_sol = {
    beta : RealVector.vector,
    rMat : RealVector.vector,
    q1Mat : RealVector.vector,
    edf : real,
    logDetH : real,
    hInv : RealVector.vector
  }

  (* Build S_lambda = sum_m lambda_m S_m and stack R_S = [sqrt(lambda_m) R_{s,m}] *)
  fun assemblePenalty (pTotal : int, smooths : smooth_built list, lambdas : real vector)
    : RealVector.vector * int * RealVector.vector =
    let
      val sArr = RealArray.array (pTotal * pTotal, 0.0)
      fun countRows ([], _, acc) = acc
        | countRows (sb :: rest, lIdx, acc) =
            let
              fun cntP ([], k, rAcc) = (k, rAcc)
                | cntP ((rk, _) :: ps, k, rAcc) =
                    let val lam = Vector.sub (lambdas, k)
                    in cntP (ps, k + 1, if lam > 0.0 then rAcc + rk else rAcc) end
              val (nextIdx, rNext) = cntP (#penRoots sb, lIdx, acc)
            in
              countRows (rest, nextIdx, rNext)
            end
      val rS = countRows (smooths, 0, 0)
      val rsArr = RealArray.array (rS * pTotal, 0.0)
      fun addSmooths ([], _, rowOff) = rowOff
        | addSmooths (sb :: rest, lIdx, rowOff) =
            let
              val cs = #colStart sb
              val cc = #colCount sb
              fun addPens ([], [], k, curRow) = (k, curRow)
                | addPens (pm :: ps, (rk, rootV) :: rts, k, curRow) =
                    let
                      val lam = Vector.sub (lambdas, k)
                      val sqrtLam = if lam > 0.0 then Math.sqrt lam else 0.0
                      fun loopI i =
                        if i >= cc then ()
                        else
                          let
                            fun loopJ j =
                              if j >= cc then ()
                              else
                                let val idx = (cs + i) * pTotal + (cs + j)
                                in
                                  RealArray.update (sArr, idx,
                                    RealArray.sub (sArr, idx) + lam * RealVector.sub (pm, i * cc + j));
                                  loopJ (j + 1)
                                end
                          in loopJ 0; loopI (i + 1) end
                      fun copyRoot r =
                        if r >= rk then ()
                        else
                          let
                            val dstOff = (curRow + r) * pTotal + cs
                            val srcOff = r * cc
                            fun cpC j =
                              if j >= cc then ()
                              else (RealArray.update (rsArr, dstOff + j, sqrtLam * RealVector.sub (rootV, srcOff + j));
                                    cpC (j + 1))
                          in cpC 0; copyRoot (r + 1) end
                      val nextRow =
                        if lam > 0.0 andalso rk > 0 then (copyRoot 0; curRow + rk)
                        else curRow
                    in
                      loopI 0; addPens (ps, rts, k + 1, nextRow)
                    end
                | addPens (_, _, k, curRow) = (k, curRow)
              val (nextIdx, nextRow) = addPens (#penalties sb, #penRoots sb, lIdx, rowOff)
            in
              addSmooths (rest, nextIdx, nextRow)
            end
      val _ = addSmooths (smooths, 0, 0)
    in
      (RealArray.vector sArr, rS, RealArray.vector rsArr)
    end

  fun solvePenalizedWls (n : int, pTotal : int, xFull : RealVector.vector,
                        zMinusOff : RealVector.vector, sqrtW : RealVector.vector,
                        rS : int, rSMat : RealVector.vector, sMat : RealVector.vector,
                        computeCovAndDet : bool) : pen_wls_sol =
    let
      val mAug = Int.max (pTotal, rS + n)
      val aArr = RealArray.array (mAug * pTotal, 0.0)
      val b1Vec = RealVector.tabulate (n, fn i => RealVector.sub (sqrtW, i) * RealVector.sub (zMinusOff, i))
      (* Place R_S rows (sorted descending by norm) before W^{1/2} X for row-wise backward-stable Householder QR *)
      val rOrder =
        let
          val rowNorms = List.tabulate (rS, fn r =>
            let
              val srcOff = r * pTotal
              fun sumSq (j, acc) =
                if j >= pTotal then acc
                else let val v = RealVector.sub (rSMat, srcOff + j) in sumSq (j + 1, acc + v * v) end
            in (r, sumSq (0, 0.0)) end)
          val sorted = ListSort.sort (fn ((_, a), (_, b)) => Real.compare (b, a)) rowNorms
        in Array.fromList (List.map #1 sorted) end
      val () =
        let
          fun fillR r =
            if r >= rS then ()
            else
              let
                val srcRow = Array.sub (rOrder, r)
                val srcOff = srcRow * pTotal
                val dstOff = r * pTotal
                fun fillC j =
                  if j >= pTotal then ()
                  else (RealArray.update (aArr, dstOff + j, RealVector.sub (rSMat, srcOff + j)); fillC (j + 1))
              in fillC 0; fillR (r + 1) end
          fun fillX i =
            if i >= n then ()
            else
              let
                val sw = RealVector.sub (sqrtW, i)
                val srcOff = i * pTotal
                val dstOff = (rS + i) * pTotal
                fun fillC j =
                  if j >= pTotal then ()
                  else (RealArray.update (aArr, dstOff + j, sw * RealVector.sub (xFull, srcOff + j)); fillC (j + 1))
              in fillC 0; fillX (i + 1) end
        in fillR 0; fillX 0 end
      val aTen = T.fromRealVector ([mAug, pTotal], RealArray.vector aArr)
      val {q, r} = L.qr {mode = L.QrReduced} aTen
      val rVec = T.toRealVector r
      val maxR =
        let fun mx (j, a) = if j >= pTotal then a else mx (j + 1, Real.max (a, Real.abs (RealVector.sub (rVec, j * pTotal + j))))
        in mx (0, 0.0) end
      val minR =
        let fun mn (j, a) = if j >= pTotal then a else mn (j + 1, Real.min (a, Real.abs (RealVector.sub (rVec, j * pTotal + j))))
        in mn (0, Real.posInf) end
      val q1Ten = T.contiguous (T.slice (q, [T.Range {start = SOME rS, stop = SOME (rS + n), step = SOME 1}, T.All]))
      val q1Vec = T.toRealVector q1Ten
    in
      if maxR > 0.0 andalso minR > 1.0e~11 * maxR then
        let
          val q1tb = B.mv (T.transpose2d q1Ten, T.fromRealVector ([n], b1Vec))
          val betaT = L.solveTriangular {uplo = L.Upper, trans = B.NoTrans, unitDiag = false} (r, q1tb)
          val edf = RealVector.foldl (fn (v, acc) => acc + v * v) 0.0 q1Vec
          val (logDetH, hInv) =
            if not computeCovAndDet then (0.0, RealVector.fromList [])
            else
              let
                fun sumLog (j, acc) =
                  if j >= pTotal then 2.0 * acc
                  else sumLog (j + 1, acc + Math.ln (Real.abs (RealVector.sub (rVec, j * pTotal + j))))
                val eyeP = T.identity D.f64 pTotal
                val rInv = L.solveTriangular {uplo = L.Upper, trans = B.NoTrans, unitDiag = false} (r, eyeP)
                val hInvT = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = rInv, b = rInv, beta = 0.0, c = NONE}
              in
                (sumLog (0, 0.0), T.toRealVector hInvT)
              end
        in
          {beta = T.toRealVector betaT, rMat = rVec, q1Mat = q1Vec, edf = edf, logDetH = logDetH, hInv = hInv}
        end
      else
        (* Rank-deficient fallback via Jacobi SVD of augmented matrix A = [R_S; W^{1/2} X] *)
        let
          val {u, s, vh} = L.svd {mode = L.SvdReduced, algo = L.SvdBidiagQr} aTen
          val uV = T.toRealVector u
          val sV = T.toRealVector s
          val vhV = T.toRealVector vh
          val maxS = RealVector.foldl (fn (v, mx) => Real.max (mx, v)) 0.0 sV
          val sTol = if maxS > 0.0 then 1.0e~12 * maxS else 0.0
          val u1tb = RealArray.array (pTotal, 0.0)
          val edfRef = ref 0.0
          val logDetRef = ref 0.0
          val invS = RealArray.array (pTotal, 0.0)
          val invS2 = RealArray.array (pTotal, 0.0)
          val () =
            let
              fun initJ j =
                if j >= pTotal then ()
                else
                  let val sj = RealVector.sub (sV, j)
                  in
                    if sj > sTol then
                      let val iv = 1.0 / sj
                      in
                        RealArray.update (invS, j, iv);
                        RealArray.update (invS2, j, iv * iv);
                        logDetRef := !logDetRef + 2.0 * Math.ln sj
                      end
                    else ();
                    initJ (j + 1)
                  end
              fun accumRows i =
                if i >= n then ()
                else
                  let
                    val uOff = (rS + i) * pTotal
                    val bi = RealVector.sub (b1Vec, i)
                    fun loopJ j =
                      if j >= pTotal then ()
                      else
                        if RealArray.sub (invS, j) > 0.0 then
                          let val uij = RealVector.sub (uV, uOff + j)
                          in
                            edfRef := !edfRef + uij * uij;
                            RealArray.update (u1tb, j, RealArray.sub (u1tb, j) + uij * bi);
                            loopJ (j + 1)
                          end
                        else loopJ (j + 1)
                  in loopJ 0; accumRows (i + 1) end
            in
              initJ 0; accumRows 0
            end
          val betaV = RealVector.tabulate (pTotal, fn a =>
            let
              fun sumJ (j, acc) =
                if j >= pTotal then acc
                else
                  let val iv = RealArray.sub (invS, j)
                  in
                    if iv > 0.0 then
                      sumJ (j + 1, acc + RealVector.sub (vhV, j * pTotal + a) * iv * RealArray.sub (u1tb, j))
                    else sumJ (j + 1, acc)
                  end
            in sumJ (0, 0.0) end)
          val hInvV =
            if not computeCovAndDet then RealVector.fromList []
            else
              RealVector.tabulate (pTotal * pTotal, fn idx =>
                let
                  val a = idx div pTotal
                  val b = idx mod pTotal
                  fun sumJ (j, acc) =
                    if j >= pTotal then acc
                    else
                      let val iv2 = RealArray.sub (invS2, j)
                      in
                        if iv2 > 0.0 then
                          sumJ (j + 1, acc + iv2 * RealVector.sub (vhV, j * pTotal + a) * RealVector.sub (vhV, j * pTotal + b))
                        else sumJ (j + 1, acc)
                      end
                in sumJ (0, 0.0) end)
        in
          {beta = betaV, rMat = RealVector.fromList [], q1Mat = RealVector.fromList [],
           edf = !edfRef, logDetH = !logDetRef, hInv = hInvV}
        end
    end

  fun evalEtaMu (fam : Glm.family, el : eff_link, n : int, pTotal : int, xFull : RealVector.vector,
                 offsetOpt : RealVector.vector option, beta : RealVector.vector)
    : (RealVector.vector * RealVector.vector) option =
    let
      val etaArr = RealArray.array (n, 0.0)
      val muArr = RealArray.array (n, 0.0)
      val useBinomExact = isUnitIntervalFamily fam andalso isUnitIntervalLink el
      fun loop i =
        if i >= n then SOME (RealArray.vector etaArr, RealArray.vector muArr)
        else
          let
            val off = i * pTotal
            fun dot (j, acc) =
              if j >= pTotal then acc
              else dot (j + 1, acc + RealVector.sub (xFull, off + j) * RealVector.sub (beta, j))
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

  fun computeDevPearScore (fam : Glm.family, el : eff_link, n : int, pTotal : int,
                           xFull : RealVector.vector, y : RealVector.vector,
                           weightsOpt : RealVector.vector option,
                           eta : RealVector.vector, mu : RealVector.vector,
                           beta : RealVector.vector, rS : int, rSMat : RealVector.vector)
    : real * real * real * real =
    let
      fun wAt i = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
      val isBinom = isUnitIntervalFamily fam
      val gArr = RealArray.array (pTotal, 0.0)
      fun loop (i, devAcc, pearAcc) =
        if i >= n then (devAcc, pearAcc)
        else
          let val wi = wAt i
          in
            if wi <= 0.0 then loop (i + 1, devAcc, pearAcc)
            else
              let
                val yi = RealVector.sub (y, i)
                val mui = RealVector.sub (mu, i)
                val etai = RealVector.sub (eta, i)
                val di = wi * unitDevianceEta (fam, el, yi, etai, mui)
                val (diff, vmu, ratio) =
                  if isBinom then
                    let
                      val b = binomialEval (el, etai)
                      val d =
                        if yi >= 1.0 then #oneMinusMu b
                        else if yi <= 0.0 then ~(#mu b)
                        else yi - #mu b
                      val v = Real.max (1.0e~300, #mu b * #oneMinusMu b)
                    in (d, v, #ratio b) end
                  else
                    let
                      val v = varianceFn (fam, mui)
                      val r =
                        case (fam, el) of
                          (Glm.FamPoisson, ELLog) => 1.0
                        | (Glm.FamQuasiPoisson, ELLog) => 1.0
                        | (Glm.FamGamma, ELInverse) => ~1.0
                        | (Glm.FamInverseGaussian, ELInverseSq) => ~0.5
                        | _ => linkDeriv (el, etai, mui) / v
                    in (yi - mui, v, r) end
                val pear = wi * (diff * diff) / vmu
                val si = wi * diff * ratio
                val rowOff = i * pTotal
                fun updJ j =
                  if j >= pTotal then ()
                  else (RealArray.update (gArr, j, RealArray.sub (gArr, j) + si * RealVector.sub (xFull, rowOff + j));
                        updJ (j + 1))
                val () = updJ 0
              in
                loop (i + 1, devAcc + di, pearAcc + pear)
              end
          end
      val (dev, pear) = loop (0, 0.0, 0.0)
      val rsBeta = RealArray.array (rS, 0.0)
      val sbArr = RealArray.array (pTotal, 0.0)
      fun compRsB (r, penAcc) =
        if r >= rS then penAcc
        else
          let
            val off = r * pTotal
            fun dot (j, acc) =
              if j >= pTotal then acc
              else dot (j + 1, acc + RealVector.sub (rSMat, off + j) * RealVector.sub (beta, j))
            val rb = dot (0, 0.0)
            fun addSb j =
              if j >= pTotal then ()
              else (RealArray.update (sbArr, j, RealArray.sub (sbArr, j) + rb * RealVector.sub (rSMat, off + j));
                    addSb (j + 1))
          in
            RealArray.update (rsBeta, r, rb);
            addSb 0;
            compRsB (r + 1, penAcc + rb * rb)
          end
      val bSb = compRsB (0, 0.0)
      val penScoreInf =
        let
          fun maxScore (j, mx) =
            if j >= pTotal then mx
            else maxScore (j + 1, Real.max (mx, Real.abs (RealArray.sub (gArr, j) - RealArray.sub (sbArr, j))))
        in maxScore (0, 0.0) end
    in
      (dev, pear, bSb, penScoreInf)
    end

  type pirls_out = {
    beta : RealVector.vector,
    eta : RealVector.vector,
    mu : RealVector.vector,
    sqrtW : RealVector.vector,
    deviance : real,
    pearsonChi2 : real,
    bSb : real,
    edf : real,
    logDetH : real,
    hInv : RealVector.vector,
    rMat : RealVector.vector,
    q1Mat : RealVector.vector,
    iterations : int,
    converged : bool
  }

  fun runPirls (fam : Glm.family, el : eff_link, n : int, pTotal : int,
                xFull : RealVector.vector, y : RealVector.vector,
                weightsOpt : RealVector.vector option, offsetOpt : RealVector.vector option,
                smooths : smooth_built list, lambdas : real vector,
                maxIter : int, tol : real, initBetaOpt : RealVector.vector option,
                needFullMatrices : bool) : pirls_out =
    let
      fun wAt i = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
      val (sMat, rS, rSMat) = assemblePenalty (pTotal, smooths, lambdas)
      val sqrtPriorW = RealVector.tabulate (n, fn i => Math.sqrt (wAt i))
      val isGaussId = case (fam, el) of (Glm.FamGaussian, ELIdentity) => true | _ => false
    in
      if isGaussId then
        let
          val zMinusOff = RealVector.tabulate (n, fn i =>
            RealVector.sub (y, i) - (case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)))
          val sol = solvePenalizedWls (n, pTotal, xFull, zMinusOff, sqrtPriorW, rS, rSMat, sMat, true)
          val beta = #beta sol
          val (eta, mu) = Option.valOf (evalEtaMu (fam, el, n, pTotal, xFull, offsetOpt, beta))
          val (dev, pear, bSb, _) =
            computeDevPearScore (fam, el, n, pTotal, xFull, y, weightsOpt, eta, mu, beta, rS, rSMat)
        in
          {
            beta = beta, eta = eta, mu = mu, sqrtW = sqrtPriorW,
            deviance = dev, pearsonChi2 = pear, bSb = bSb,
            edf = #edf sol, logDetH = #logDetH sol, hInv = #hInv sol,
            rMat = #rMat sol, q1Mat = #q1Mat sol, iterations = 1, converged = true
          }
        end
      else
        let
          val (beta0, eta0, mu0) =
            case initBetaOpt of
              SOME b =>
                (case evalEtaMu (fam, el, n, pTotal, xFull, offsetOpt, b) of
                   SOME (et, m) => (b, et, m)
                 | NONE =>
                     let val muInit = initMuVector (fam, n, y)
                         val etaT = RealVector.tabulate (n, fn i =>
                           linkEta (el, RealVector.sub (muInit, i))
                           - (case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)))
                         val s0 = solvePenalizedWls (n, pTotal, xFull, etaT, sqrtPriorW, rS, rSMat, sMat, false)
                     in
                       case evalEtaMu (fam, el, n, pTotal, xFull, offsetOpt, #beta s0) of
                         SOME (et, m) => (#beta s0, et, m)
                       | NONE =>
                           let val bZero = RealVector.tabulate (pTotal, fn _ => 0.0)
                           in
                             case evalEtaMu (fam, el, n, pTotal, xFull, offsetOpt, bZero) of
                               SOME (et, m) => (bZero, et, m)
                             | NONE => StatsError.fail (StatsError.ConvergenceFailure, "failed to initialize valid GAM mean")
                           end
                     end)
            | NONE =>
                let
                  val muInit = initMuVector (fam, n, y)
                  val etaT = RealVector.tabulate (n, fn i =>
                    linkEta (el, RealVector.sub (muInit, i))
                    - (case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)))
                  val s0 = solvePenalizedWls (n, pTotal, xFull, etaT, sqrtPriorW, rS, rSMat, sMat, false)
                in
                  case evalEtaMu (fam, el, n, pTotal, xFull, offsetOpt, #beta s0) of
                    SOME (et, m) => (#beta s0, et, m)
                  | NONE =>
                      let
                        val yMean =
                          let
                            fun s (i, num, den) =
                              if i >= n then num / Real.max (1.0e~30, den)
                              else let val wi = wAt i in s (i + 1, num + wi * RealVector.sub (y, i), den + wi) end
                          in s (0, 0.0, 0.0) end
                        val muC =
                          if isUnitIntervalFamily fam then clamp (1.0e~3, 1.0 - 1.0e~3, yMean)
                          else Real.max (1.0e~3, yMean)
                        val etaC = linkEta (el, muC)
                        val etaCVec = RealVector.tabulate (n, fn i =>
                          etaC - (case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)))
                        val sC = solvePenalizedWls (n, pTotal, xFull, etaCVec, sqrtPriorW, rS, rSMat, sMat, false)
                      in
                        case evalEtaMu (fam, el, n, pTotal, xFull, offsetOpt, #beta sC) of
                          SOME (et, m) => (#beta sC, et, m)
                        | NONE =>
                            let val bZero = RealVector.tabulate (pTotal, fn _ => 0.0)
                            in
                              case evalEtaMu (fam, el, n, pTotal, xFull, offsetOpt, bZero) of
                                SOME (et, m) => (bZero, et, m)
                              | NONE => StatsError.fail (StatsError.ConvergenceFailure, "failed to initialize valid GAM mean")
                            end
                      end
                end

          val isBinom = isUnitIntervalFamily fam
          fun workingSystem (eta : RealVector.vector, mu : RealVector.vector) =
            let
              val sqrtW = RealVector.tabulate (n, fn i =>
                let val wi = wAt i
                in
                  if wi <= 0.0 then 0.0
                  else
                    let
                      val mui = RealVector.sub (mu, i)
                      val etai = RealVector.sub (eta, i)
                      val wVal =
                        if isBinom then
                          let val bb = binomialEval (el, etai)
                          in wi * #dmu bb * #ratio bb end
                        else
                          let
                            val dmu = linkDeriv (el, etai, mui)
                            val vmu = varianceFn (fam, mui)
                          in wi * (dmu * dmu) / vmu end
                    in if Real.isFinite wVal andalso wVal > 0.0 then Math.sqrt wVal else 0.0 end
                end)
              val zMinusOff = RealVector.tabulate (n, fn i =>
                let
                  val yi = RealVector.sub (y, i)
                  val mui = RealVector.sub (mu, i)
                  val etai = RealVector.sub (eta, i)
                  val oVal = case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)
                  val stepZ =
                    if isBinom then
                      let val bb = binomialEval (el, etai)
                      in
                        case el of
                          ELLogit =>
                            let
                              val pSafe = Real.max (1.0e~300, #mu bb)
                              val qSafe = Real.max (1.0e~300, #oneMinusMu bb)
                            in clamp (~1.0e6, 1.0e6, yi / pSafe - (1.0 - yi) / qSafe) end
                        | _ =>
                            let
                              val d =
                                if yi >= 1.0 then #oneMinusMu bb
                                else if yi <= 0.0 then ~(#mu bb)
                                else yi - #mu bb
                              val wBase = #dmu bb * #ratio bb
                            in
                              if wBase <= 1.0e~300 then 0.0
                              else clamp (~1.0e6, 1.0e6, (d * #ratio bb) / wBase)
                            end
                      end
                    else
                      let val dmu = linkDeriv (el, etai, mui)
                      in if Real.abs dmu <= 1.0e~300 then 0.0 else (yi - mui) / dmu end
                in (etai - oVal) + stepZ end)
            in
              (sqrtW, zMinusOff)
            end

          fun finish (beta, eta, mu, dev, pear, bSb, iters, conv) =
            let
              val (sqrtW, zMinusOff) = workingSystem (eta, mu)
              val sol = solvePenalizedWls (n, pTotal, xFull, zMinusOff, sqrtW, rS, rSMat, sMat, true)
              val _ = needFullMatrices
            in
              {
                beta = beta, eta = eta, mu = mu, sqrtW = sqrtW,
                deviance = dev, pearsonChi2 = pear, bSb = bSb,
                edf = #edf sol, logDetH = #logDetH sol, hInv = #hInv sol,
                rMat = #rMat sol, q1Mat = #q1Mat sol, iterations = iters, converged = conv
              }
            end

          val (dev0, pear0, bSb0, sc0) =
            computeDevPearScore (fam, el, n, pTotal, xFull, y, weightsOpt, eta0, mu0, beta0, rS, rSMat)
          val scoreTarget = Real.min (tol, 1.0e~12)

          fun loop (iter, beta, eta, mu, dev, pear, bSb, scInf) =
            let
              val pDev = dev + bSb
            in
              if iter >= 1 andalso scInf <= scoreTarget then
                finish (beta, eta, mu, dev, pear, bSb, iter, true)
              else if iter >= maxIter then
                finish (beta, eta, mu, dev, pear, bSb, iter, scInf <= Real.max (tol, 1.0e~7))
              else
                let
                  val (sqrtW, zMinusOff) = workingSystem (eta, mu)
                  val sol = solvePenalizedWls (n, pTotal, xFull, zMinusOff, sqrtW, rS, rSMat, sMat, false)
                  val betaCand = #beta sol
                  fun tryStep (kHalve, step) =
                    if kHalve > 30 then NONE
                    else
                      let
                        val bTry =
                          if Real.== (step, 1.0) then betaCand
                          else RealVector.tabulate (pTotal, fn j =>
                            RealVector.sub (beta, j) + step * (RealVector.sub (betaCand, j) - RealVector.sub (beta, j)))
                      in
                        case evalEtaMu (fam, el, n, pTotal, xFull, offsetOpt, bTry) of
                          NONE => tryStep (kHalve + 1, 0.5 * step)
                        | SOME (etTry, muTry) =>
                            let
                              val (dT, pT, bsbT, scT) =
                                computeDevPearScore (fam, el, n, pTotal, xFull, y, weightsOpt, etTry, muTry, bTry, rS, rSMat)
                              val pDevT = dT + bsbT
                              val tolD = 1.0e~11 * (1.0 + Real.abs pDev)
                            in
                              if Real.isFinite pDevT andalso (pDevT <= pDev + tolD orelse scT < 0.9 * scInf) then
                                SOME (bTry, etTry, muTry, dT, pT, bsbT, scT)
                              else
                                tryStep (kHalve + 1, 0.5 * step)
                            end
                      end
                in
                  case tryStep (0, 1.0) of
                    SOME (bN, etN, muN, dN, pN, bsbN, scN) =>
                      let
                        val pDevN = dN + bsbN
                        val relD = Real.abs (pDev - pDevN) / (0.1 + Real.abs pDevN)
                        val maxB = RealVector.foldli (fn (j, v, mx) =>
                          Real.max (mx, Real.abs (v - RealVector.sub (beta, j)))) 0.0 bN
                      in
                        if (relD <= tol andalso (scN <= Real.max (tol, 1.0e~12) orelse maxB <= 1.0e~12)) orelse maxB <= 1.0e~14 then
                          finish (bN, etN, muN, dN, pN, bsbN, iter + 1, true)
                        else
                          loop (iter + 1, bN, etN, muN, dN, pN, bsbN, scN)
                      end
                  | NONE =>
                      finish (beta, eta, mu, dev, pear, bSb, iter, scInf <= Real.max (tol, 1.0e~7))
                end
            end
        in
          loop (0, beta0, eta0, mu0, dev0, pear0, bSb0, sc0)
        end
    end

  (* ---- Outer Criteria: GCV, UBRE, Wood (2011) REML ---- *)

  fun logDetPenalty (smooths : smooth_built list, lambdas : real vector) : real * real vector =
    let
      val mTotal = Vector.length lambdas
      val gradArr = Array.array (mTotal, 0.0)
      fun walk ([], _, acc) = acc
        | walk (sb :: rest, lIdx, acc) =
            let
              val r = #penRank sb
              val nPens = length (#penalties sb)
            in
              if r = 0 then walk (rest, lIdx + nPens, acc)
              else if nPens = 1 then
                let
                  val lam = Vector.sub (lambdas, lIdx)
                in
                  if lam <= 0.0 then
                    (Array.update (gradArr, lIdx, 0.0);
                     walk (rest, lIdx + 1, Real.negInf))
                  else
                    let val ld = Real.fromInt r * Math.ln lam + #ldetBase sb
                    in
                      Array.update (gradArr, lIdx, Real.fromInt r);
                      walk (rest, lIdx + 1, if Real.isFinite acc then acc + ld else Real.negInf)
                    end
                end
              else
                let
                  val subMs = #penSubMats sb
                  val subRoots = #penSubRoots sb
                  val lam1 = Vector.sub (lambdas, lIdx)
                  val lam2 = Vector.sub (lambdas, lIdx + 1)
                  val sm1 = List.nth (subMs, 0)
                  val sm2 = List.nth (subMs, 1)
                  val (rk1, rt1) = List.nth (subRoots, 0)
                  val (rk2, rt2) = List.nth (subRoots, 1)
                in
                  if lam1 <= 0.0 andalso lam2 <= 0.0 then
                    (Array.update (gradArr, lIdx, 0.0);
                     Array.update (gradArr, lIdx + 1, 0.0);
                     walk (rest, lIdx + 2, Real.negInf))
                  else
                    let
                      val mRows = rk1 + rk2
                      val mArr = RealArray.array (mRows * r, 0.0)
                      val s1 = if lam1 > 0.0 then Math.sqrt lam1 else 0.0
                      val s2 = if lam2 > 0.0 then Math.sqrt lam2 else 0.0
                      val rowList =
                        List.tabulate (rk1, fn i => (s1, rt1, i)) @ List.tabulate (rk2, fn i => (s2, rt2, i))
                      val sortedRows =
                        ListSort.sort (fn ((sa, _, _), (sb2, _, _)) => Real.compare (sb2, sa)) rowList
                      val () =
                        let
                          fun fillSorted ([], _) = ()
                            | fillSorted ((sLam, rt, srcRow) :: restR, dstRow) =
                                let
                                  val sOff = srcRow * r
                                  val dOff = dstRow * r
                                  fun lpCol j =
                                    if j >= r then ()
                                    else (RealArray.update (mArr, dOff + j, sLam * RealVector.sub (rt, sOff + j));
                                          lpCol (j + 1))
                                in lpCol 0; fillSorted (restR, dstRow + 1) end
                        in fillSorted (sortedRows, 0) end
                      val mTen = T.fromRealVector ([mRows, r], RealArray.vector mArr)
                      val (ldBlock, sInv) =
                        let
                          val qrOk =
                            if mRows < r then NONE
                            else
                              let
                                val {r = rM, ...} = L.qr {mode = L.QrROnly} mTen
                                val rMV = T.toRealVector rM
                                fun mm (k, mn, mx) =
                                  if k >= r then (mn, mx)
                                  else
                                    let val d = Real.abs (RealVector.sub (rMV, k * r + k))
                                    in mm (k + 1, Real.min (mn, d), Real.max (mx, d)) end
                                val (minD, maxD) = mm (0, Real.posInf, 0.0)
                              in
                                if maxD > 0.0 andalso minD > 1.0e~12 * maxD then
                                  let
                                    fun sumLog (k, s) =
                                      if k >= r then 2.0 * s
                                      else sumLog (k + 1, s + Math.ln (Real.abs (RealVector.sub (rMV, k * r + k))))
                                    val eyeR = T.identity D.f64 r
                                    val rInv = L.solveTriangular {uplo = L.Upper, trans = B.NoTrans, unitDiag = false} (rM, eyeR)
                                    val sInvV = T.toRealVector (B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = rInv, b = rInv, beta = 0.0, c = NONE})
                                  in SOME (sumLog (0, 0.0), sInvV) end
                                else NONE
                              end
                        in
                          case qrOk of
                            SOME res => res
                          | NONE =>
                              (* Rank-deficient penalty sum (e.g. one lambda = 0): SVD pseudo-determinant & pseudoinverse *)
                              let
                                val {s = sSing, vh = vhT, ...} = L.svd {mode = L.SvdReduced, algo = L.SvdBidiagQr} mTen
                                val sV = T.toRealVector sSing
                                val vhV = T.toRealVector vhT
                                val kSing = RealVector.length sV
                                val maxS = RealVector.foldl Real.max 0.0 sV
                                val sTol = if maxS > 0.0 then 1.0e~12 * maxS else 0.0
                                fun accS (k, sAcc, cnt) =
                                  if k >= kSing then (2.0 * sAcc, cnt)
                                  else
                                    let val sk = RealVector.sub (sV, k)
                                    in if sk > sTol then accS (k + 1, sAcc + Math.ln sk, cnt + 1) else accS (k + 1, sAcc, cnt) end
                                val (ldSum, nPosS) = accS (0, 0.0, 0)
                                val sInvV = RealVector.tabulate (r * r, fn idx =>
                                  let
                                    val a = idx div r
                                    val b = idx mod r
                                    fun sumK (k, accK) =
                                      if k >= kSing then accK
                                      else
                                        let val sk = RealVector.sub (sV, k)
                                        in
                                          if sk > sTol then
                                            sumK (k + 1, accK + (RealVector.sub (vhV, k * r + a) * RealVector.sub (vhV, k * r + b)) / (sk * sk))
                                          else sumK (k + 1, accK)
                                        end
                                  in sumK (0, 0.0) end)
                              in
                                (if nPosS = 0 then Real.negInf else ldSum, sInvV)
                              end
                        end
                      fun trProd (sm : RealVector.vector) : real =
                        let
                          fun loop (idx, s) =
                            if idx >= r * r then s
                            else loop (idx + 1, s + RealVector.sub (sInv, idx) * RealVector.sub (sm, idx))
                        in loop (0, 0.0) end
                    in
                      Array.update (gradArr, lIdx, lam1 * trProd sm1);
                      Array.update (gradArr, lIdx + 1, lam2 * trProd sm2);
                      walk (rest, lIdx + 2, if Real.isFinite acc andalso Real.isFinite ldBlock then acc + ldBlock else Real.negInf)
                    end
                end
            end
      val ldet = walk (smooths, 0, 0.0)
    in
      (ldet, Array.vector gradArr)
    end

  fun computeCriteria (fam : Glm.family, nEff : int, nullSpaceDim : int, ubreScale : real,
                       smooths : smooth_built list, lambdas : real vector, out : pirls_out)
    : {gcv : real, ubre : real, reml : real, ldetSGrad : real vector} =
    let
      val nf = Real.fromInt nEff
      val edf = #edf out
      val dev = #deviance out
      val bSb = #bSb out
      val denomGcv = nf - edf
      val gcv =
        if denomGcv <= 1.0e~6 then
          let val pen = 1.0e~6 - denomGcv
          in 1.0e12 * (1.0 + pen * pen) end
        else (nf * dev) / (denomGcv * denomGcv)
      val ubre = dev / nf + 2.0 * ubreScale * edf / nf - ubreScale
      val (ldetS, ldetSGrad) = logDetPenalty (smooths, lambdas)
      val reml =
        if isKnownScaleFamily fam then
          0.5 * (dev + bSb + #logDetH out - ldetS)
        else
          let
            val dfReml = Real.fromInt (Int.max (1, nEff - nullSpaceDim))
            val phiReml = Real.max (1.0e~15, (dev + bSb) / dfReml)
          in
            0.5 * ((dev + bSb) / phiReml + dfReml * Math.ln (2.0 * Math.pi * phiReml) + #logDetH out - ldetS)
          end
    in
      {gcv = gcv, ubre = ubre, reml = reml, ldetSGrad = ldetSGrad}
    end

  fun selectCriterion (crit : criterion, c : {gcv : real, ubre : real, reml : real, ldetSGrad : real vector}) : real =
    case crit of
      CritGcv => #gcv c
    | CritUbre => #ubre c
    | CritReml => #reml c

  (* Exact analytic REML gradient for Gaussian + Identity link *)
  fun analyticGaussianRemlGrad (pTotal : int, nEff : int, nullSpaceDim : int,
                                smooths : smooth_built list, lambdas : real vector,
                                out : pirls_out, ldetSGrad : real vector) : real vector =
    let
      val dfReml = Real.fromInt (Int.max (1, nEff - nullSpaceDim))
      val phiReml = Real.max (1.0e~15, (#deviance out + #bSb out) / dfReml)
      val beta = #beta out
      val hInv = #hInv out
      val mTotal = Vector.length lambdas
      val gArr = Array.array (mTotal, 0.0)
      fun walk ([], _) = ()
        | walk (sb :: rest, lIdx) =
            let
              val cs = #colStart sb
              val cc = #colCount sb
              fun walkP ([], [], k) = k
                | walkP (pm :: ps, (rk, rt) :: rts, k) =
                    let
                      val lam = Vector.sub (lambdas, k)
                      fun sumRt (r, acc) =
                        if r >= rk then acc
                        else
                          let
                            val off = r * cc
                            fun dot (j, s) =
                              if j >= cc then s
                              else dot (j + 1, s + RealVector.sub (rt, off + j) * RealVector.sub (beta, cs + j))
                            val rb = dot (0, 0.0)
                          in sumRt (r + 1, acc + rb * rb) end
                      val bSmB = sumRt (0, 0.0)
                      fun trLoop (i, trAcc) =
                        if i >= cc then trAcc
                        else
                          let
                            fun innerJ (j, trRow) =
                              if j >= cc then trRow
                              else innerJ (j + 1, trRow + RealVector.sub (pm, i * cc + j) * RealVector.sub (hInv, (cs + i) * pTotal + (cs + j)))
                          in trLoop (i + 1, trAcc + innerJ (0, 0.0)) end
                      val trHInvSm = trLoop (0, 0.0)
                      val dldS = Vector.sub (ldetSGrad, k)
                      val g = 0.5 * (lam * bSmB / phiReml + lam * trHInvSm - dldS)
                    in
                      Array.update (gArr, k, g);
                      walkP (ps, rts, k + 1)
                    end
                | walkP (_, _, k) = k
              val nextIdx = walkP (#penalties sb, #penRoots sb, lIdx)
            in
              walk (rest, nextIdx)
            end
      val () = walk (smooths, 0)
    in
      Array.vector gArr
    end

  (* Exact analytic REML gradient for canonical known-scale Poisson/Binomial GAMs *)
  fun analyticCanonicalRemlGrad (fam : Glm.family, n : int, pTotal : int,
                                 xFull : RealVector.vector, weightsOpt : RealVector.vector option,
                                 smooths : smooth_built list, lambdas : real vector,
                                 out : pirls_out, ldetSGrad : real vector) : real vector =
    let
      fun wAt i = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
      val beta = #beta out
      val mu = #mu out
      val eta = #eta out
      val hInv = #hInv out
      val xTen = T.fromRealVector ([n, pTotal], xFull)
      val hInvTen = T.fromRealVector ([pTotal, pTotal], hInv)
      val xHInvTen = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = xTen, b = hInvTen, beta = 0.0, c = NONE}
      val xHInvV = T.toRealVector xHInvTen
      val dVec = RealVector.tabulate (n, fn i =>
        let
          val wi = wAt i
        in
          if wi <= 0.0 then 0.0
          else
            let
              val mui = RealVector.sub (mu, i)
              val dwDEta =
                case fam of
                  Glm.FamPoisson => wi * mui
                | Glm.FamBinomial =>
                    let val b = binomialEval (ELLogit, RealVector.sub (eta, i))
                    in wi * #mu b * #oneMinusMu b * (#oneMinusMu b - #mu b) end
                | _ => 0.0
              val off = i * pTotal
              fun dot (j, acc) =
                if j >= pTotal then acc
                else dot (j + 1, acc + RealVector.sub (xFull, off + j) * RealVector.sub (xHInvV, off + j))
            in
              dwDEta * dot (0, 0.0)
            end
        end)
      val xTdTen = B.mv (T.transpose2d xTen, T.fromRealVector ([n], dVec))
      val uAdj = T.toRealVector (B.mv (hInvTen, xTdTen))
      val mTotal = Vector.length lambdas
      val gArr = Array.array (mTotal, 0.0)
      fun walk ([], _) = ()
        | walk (sb :: rest, lIdx) =
            let
              val cs = #colStart sb
              val cc = #colCount sb
              fun walkP ([], [], k) = k
                | walkP (pm :: ps, (rk, rt) :: rts, k) =
                    let
                      val lam = Vector.sub (lambdas, k)
                      fun sumRt (r, bAcc, uAcc) =
                        if r >= rk then (bAcc, uAcc)
                        else
                          let
                            val off = r * cc
                            fun dot (j, sb2, su2) =
                              if j >= cc then (sb2, su2)
                              else
                                let val rij = RealVector.sub (rt, off + j)
                                in dot (j + 1, sb2 + rij * RealVector.sub (beta, cs + j),
                                               su2 + rij * RealVector.sub (uAdj, cs + j)) end
                            val (rb, ru) = dot (0, 0.0, 0.0)
                          in sumRt (r + 1, bAcc + rb * rb, uAcc + ru * rb) end
                      val (bSmB, uSmB) = sumRt (0, 0.0, 0.0)
                      fun trLoop (i, trAcc) =
                        if i >= cc then trAcc
                        else
                          let
                            fun innerJ (j, trRow) =
                              if j >= cc then trRow
                              else innerJ (j + 1, trRow + RealVector.sub (pm, i * cc + j) * RealVector.sub (hInv, (cs + i) * pTotal + (cs + j)))
                          in trLoop (i + 1, trAcc + innerJ (0, 0.0)) end
                      val trHInvSm = trLoop (0, 0.0)
                      val dldS = Vector.sub (ldetSGrad, k)
                      val g = 0.5 * (lam * bSmB + lam * trHInvSm - lam * uSmB - dldS)
                    in
                      Array.update (gArr, k, g);
                      walkP (ps, rts, k + 1)
                    end
                | walkP (_, _, k) = k
              val nextIdx = walkP (#penalties sb, #penRoots sb, lIdx)
            in
              walk (rest, nextIdx)
            end
      val () = walk (smooths, 0)
    in
      Array.vector gArr
    end

  (* ---- Log-likelihood & Negative Binomial Theta Estimation ---- *)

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
              else let val lk = logWk k in if lk - acc < ~37.0 andalso k > kStar then acc else walkUp (k + 1, logSum (acc, lk)) end
            fun walkDown (k, acc) =
              if k < 1 then acc
              else let val lk = logWk k in if lk - acc < ~37.0 andalso k < kStar then acc else walkDown (k - 1, logSum (acc, lk)) end
            val logW = walkDown (kStar - 1, walkUp (kStar + 1, peak))
          in core - Math.ln y + logW end
      else
        let
          val alpha = (p - 2.0) / (p - 1.0)
          val logC = alpha * Math.ln ((p - 1.0) * phi) - Math.ln (phi * (p - 2.0))
          val x = y / Math.exp (logC / alpha)
          val r = alpha / (1.0 - alpha)
          val logXR = ~(r) * Math.ln x
          fun integrand th =
            if th <= 1.0e~12 orelse th >= Math.pi - 1.0e~12 then 0.0
            else
              let
                val s = Math.sin th
                val logU = r * (Math.ln (Math.sin (alpha * th)) - Math.ln s)
                           + Math.ln (Math.sin ((1.0 - alpha) * th)) - Math.ln s + logXR
              in
                if logU > 6.5 orelse logU < ~700.0 then 0.0
                else let val u = Math.exp logU in u * Math.exp (~u) end
              end
          val qRes = Integrate.quad {absTol = 1.0e~12, relTol = 1.0e~12, maxSubdivisions = 200}
                       (integrand, Integrate.Finite 0.0, Integrate.Finite Math.pi)
          val fAlpha = Real.max (1.0e~300, (alpha / (Math.pi * (1.0 - alpha) * x)) * #value qRes)
        in
          core + Math.ln fAlpha - logC / alpha
        end
    end

  fun gamLogLik (fam : Glm.family, el : eff_link, n : int, nEff : int, y : RealVector.vector,
                 eta : RealVector.vector, mu : RealVector.vector,
                 weightsOpt : RealVector.vector option, deviance : real) : real =
    let
      fun wAt i = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
    in
      case fam of
        Glm.FamGaussian =>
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
      | Glm.FamBinomial =>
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
                      val b = binomialEval (el, RealVector.sub (eta, i))
                      val t1 = if yi <= 0.0 then 0.0 else yi * #logMu b
                      val t2 = if yi >= 1.0 then 0.0 else (1.0 - yi) * #log1mMu b
                    in sumL (i + 1, acc + wi * (t1 + t2)) end
                end
          in sumL (0, 0.0) end
      | Glm.FamQuasiBinomial => nan
      | Glm.FamPoisson =>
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
                    in sumL (i + 1, acc + wi * (t1 - mui - Special.lgamma (yi + 1.0))) end
                end
          in sumL (0, 0.0) end
      | Glm.FamQuasiPoisson => nan
      | Glm.FamNegBin (SOME th) =>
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
                    in sumL (i + 1, acc + wi * ll) end
                end
          in sumL (0, 0.0) end
      | Glm.FamNegBin NONE => nan
      | Glm.FamGamma =>
          let
            val disp = deviance / Real.fromInt (Int.max (1, nEff))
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
                        in sumL (i + 1, acc + ll) end
                    end
              in sumL (0, 0.0) end
          end
      | Glm.FamInverseGaussian =>
          let
            val phi = deviance / Real.fromInt (Int.max (1, nEff))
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
                        in sumL (i + 1, acc + ll) end
                    end
              in sumL (0, 0.0) end
          end
      | Glm.FamTweedie p =>
          let
            val phi = Real.max (1.0e~12, deviance / Real.fromInt (Int.max (1, nEff)))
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
      fun scoreAndInfo th =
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
                  in loop (i + 1, d1 + wi * g1, d2 + wi * g2) end
              end
        in loop (0, 0.0, 0.0) end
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
                val delta = clamp (~2.0, 2.0, if hEta > 1.0e~12 then gEta / hEta else if gEta > 0.0 then 0.5 else ~0.5)
                val ll0 = negBinLogLikTheta (n, y, mu, weightsOpt, th)
                fun bt (k, s) =
                  if k > 20 then eta
                  else
                    let val eTry = clamp (minEta, maxEta, eta + s * delta)
                        val llTry = negBinLogLikTheta (n, y, mu, weightsOpt, Math.exp eTry)
                    in if Real.isFinite llTry andalso llTry >= ll0 - 1.0e~12 then eTry else bt (k + 1, 0.5 * s) end
                val etaNext = bt (0, 1.0)
              in
                if Real.abs (etaNext - eta) <= 1.0e~12 then Math.exp etaNext
                else stepEta (iter + 1, etaNext)
              end
          end
    in
      stepEta (0, Math.ln (clamp (1.0e~5, 1.0e6, thetaInit)))
    end

  (* ---- Outer Smoothing-Parameter Optimization ---- *)

  fun fitForFamily (effFam : Glm.family, el : eff_link, n : int, nEff : int, pParam : int, pTotal : int,
                    nullSpaceDim : int, xFull : RealVector.vector, y : RealVector.vector,
                    weightsOpt : RealVector.vector option, offsetOpt : RealVector.vector option,
                    smooths : smooth_built list, criterion : criterion,
                    fixedLambda : real list option, maxIter : int, tol : real)
    : real vector * pirls_out * real * int * bool =
    let
      val mPens = List.foldl (fn (sb, a) => a + length (#penalties sb)) 0 smooths
      val isGaussId = case (effFam, el) of (Glm.FamGaussian, ELIdentity) => true | _ => false
      fun wAt i = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)

      (* Scale-matched initial log-smoothing parameters rho0 = ln(tr(X_s^T W X_s) / tr(S_m)) *)
      val rho0 =
        if mPens = 0 then Vector.fromList []
        else
          let
            val rhoInitArr = Array.array (mPens, 0.0)
            fun walk ([], _) = ()
              | walk (sb :: rest, lIdx) =
                  let
                    val cs = #colStart sb
                    val cc = #colCount sb
                    fun trXtWX (i, acc) =
                      if i >= n then acc
                      else
                        let
                          val wi = wAt i
                          fun sumC (j, s) =
                            if j >= cc then s
                            else let val v = RealVector.sub (xFull, i * pTotal + cs + j)
                                 in sumC (j + 1, s + v * v) end
                        in trXtWX (i + 1, acc + wi * sumC (0, 0.0)) end
                    val xTrace = trXtWX (0, 0.0)
                    fun walkP ([], k) = k
                      | walkP (pm :: ps, k) =
                          let
                            fun trS (j, s) =
                              if j >= cc then s else trS (j + 1, s + RealVector.sub (pm, j * cc + j))
                            val sTrace = trS (0, 0.0)
                            val r0 =
                              if xTrace > 0.0 andalso sTrace > 0.0 then
                                clamp (~60.0, 60.0, Math.ln (xTrace / sTrace))
                              else 0.0
                          in
                            Array.update (rhoInitArr, k, r0);
                            walkP (ps, k + 1)
                          end
                    val nextIdx = walkP (#penalties sb, lIdx)
                  in
                    walk (rest, nextIdx)
                  end
            val () = walk (smooths, 0)
          in Array.vector rhoInitArr end

      (* Compute fixed reference scale for UBRE / Mallows Cp *)
      val ubreScale =
        if isKnownScaleFamily effFam then 1.0
        else if mPens = 0 then
          let
            val out0 = runPirls (effFam, el, n, pTotal, xFull, y, weightsOpt, offsetOpt, [], Vector.fromList [], maxIter, tol, NONE, false)
          in Real.max (1.0e~12, #pearsonChi2 out0 / Real.max (1.0, Real.fromInt nEff - #edf out0)) end
        else
          let
            val tinyLam = Vector.tabulate (mPens, fn j => Math.exp (Vector.sub (rho0, j) - 12.0))
            val out0 = runPirls (effFam, el, n, pTotal, xFull, y, weightsOpt, offsetOpt, smooths, tinyLam, maxIter, tol, NONE, false)
            val dfR = Real.max (1.0, Real.fromInt nEff - #edf out0)
          in Real.max (1.0e~12, #pearsonChi2 out0 / dfR) end
    in
      case fixedLambda of
        SOME lams =>
          let
            val () =
              if length lams <> mPens then
                StatsError.fail (StatsError.ShapeMismatch,
                  "fixedLambda length (" ^ Int.toString (length lams) ^ ") must match total smooth penalty count (" ^ Int.toString mPens ^ ")")
              else ()
            val () = List.app (fn l =>
              if not (Real.isFinite l) orelse l < 0.0 then
                StatsError.fail (StatsError.InvalidConfig, "fixedLambda entries must be finite and >= 0")
              else ()) lams
            val lamVec = Vector.fromList lams
            val out = runPirls (effFam, el, n, pTotal, xFull, y, weightsOpt, offsetOpt, smooths, lamVec, maxIter, tol, NONE, true)
          in
            (lamVec, out, ubreScale, #iterations out, #converged out)
          end
      | NONE =>
          if mPens = 0 then
            let
              val lamVec = Vector.fromList []
              val out = runPirls (effFam, el, n, pTotal, xFull, y, weightsOpt, offsetOpt, [], lamVec, maxIter, tol, NONE, true)
            in
              (lamVec, out, ubreScale, #iterations out, #converged out)
            end
          else
            let
              val lowerV = Vector.tabulate (mPens, fn j => Real.max (~80.0, Vector.sub (rho0, j) - 18.0))
              val upperV = Vector.tabulate (mPens, fn j => Real.min (80.0, Vector.sub (rho0, j) + 18.0))
              val lowerOptV = Vector.map SOME lowerV
              val upperOptV = Vector.map SOME upperV

              val lastBetaRef : RealVector.vector option ref = ref NONE
              val bestRef : (RealVector.vector * real * pirls_out) option ref = ref NONE
              val evalCountRef = ref 0
              val innerTol = Real.min (tol, 1.0e~12)

              fun evalAtRho (rhoVec : RealVector.vector, recordBest : bool) : real * pirls_out * real vector =
                let
                  val _ = evalCountRef := !evalCountRef + 1
                  val lamVec = Vector.tabulate (mPens, fn j =>
                    Math.exp (clamp (Vector.sub (lowerV, j), Vector.sub (upperV, j), RealVector.sub (rhoVec, j))))
                  val out = runPirls (effFam, el, n, pTotal, xFull, y, weightsOpt, offsetOpt, smooths,
                                      lamVec, maxIter, innerTol, !lastBetaRef, isGaussId andalso criterion = CritReml)
                  val () = lastBetaRef := SOME (#beta out)
                  val crits = computeCriteria (effFam, nEff, nullSpaceDim, ubreScale, smooths, lamVec, out)
                  val obj = selectCriterion (criterion, crits)
                  val () =
                    if recordBest andalso Real.isFinite obj then
                      (case !bestRef of
                         NONE => bestRef := SOME (rhoVec, obj, out)
                       | SOME (_, bestObj, _) =>
                           if obj < bestObj then bestRef := SOME (rhoVec, obj, out) else ())
                    else ()
                in
                  (obj, out, #ldetSGrad crits)
                end

              (* Compare rho0 vs rho0 - 3 vs rho0 + 3 to start in good curvature basin *)
              val rhoA = RealVector.tabulate (mPens, fn j => Vector.sub (rho0, j))
              val rhoB = RealVector.tabulate (mPens, fn j => clamp (Vector.sub (lowerV, j), Vector.sub (upperV, j), Vector.sub (rho0, j) - 3.0))
              val rhoC = RealVector.tabulate (mPens, fn j => clamp (Vector.sub (lowerV, j), Vector.sub (upperV, j), Vector.sub (rho0, j) + 3.0))
              val (objA, _, _) = evalAtRho (rhoA, true)
              val (objB, _, _) = evalAtRho (rhoB, true)
              val (objC, _, _) = evalAtRho (rhoC, true)
              val startRho =
                if objB <= objA andalso objB <= objC then rhoB
                else if objC <= objA andalso objC <= objB then rhoC
                else rhoA

              fun outerObj (rhoTen : T.f64) : real =
                #1 (evalAtRho (T.toRealVector rhoTen, true))

              val isCanonKnownReml =
                criterion = CritReml andalso
                (case (effFam, el) of
                   (Glm.FamPoisson, ELLog) => true
                 | (Glm.FamBinomial, ELLogit) => true
                 | _ => false)

              fun outerGrad (rhoTen : T.f64) : T.f64 =
                let
                  val rv = T.toRealVector rhoTen
                in
                  if isGaussId andalso criterion = CritReml then
                    let
                      val (_, out, ldetSGrad) = evalAtRho (rv, true)
                      val lamVec = Vector.tabulate (mPens, fn j =>
                        Math.exp (clamp (Vector.sub (lowerV, j), Vector.sub (upperV, j), RealVector.sub (rv, j))))
                      val g = analyticGaussianRemlGrad (pTotal, nEff, nullSpaceDim, smooths, lamVec, out, ldetSGrad)
                    in
                      T.fromRealVector ([mPens], RealVector.tabulate (mPens, fn j => Vector.sub (g, j)))
                    end
                  else if isCanonKnownReml then
                    let
                      val (_, out, ldetSGrad) = evalAtRho (rv, true)
                      val lamVec = Vector.tabulate (mPens, fn j =>
                        Math.exp (clamp (Vector.sub (lowerV, j), Vector.sub (upperV, j), RealVector.sub (rv, j))))
                      val g = analyticCanonicalRemlGrad (effFam, n, pTotal, xFull, weightsOpt, smooths, lamVec, out, ldetSGrad)
                    in
                      T.fromRealVector ([mPens], RealVector.tabulate (mPens, fn j => Vector.sub (g, j)))
                    end
                  else
                    let
                      val h = 1.0e~5
                      val gArr = RealArray.array (mPens, 0.0)
                      fun loop j =
                        if j >= mPens then ()
                        else
                          let
                            val loJ = Vector.sub (lowerV, j)
                            val hiJ = Vector.sub (upperV, j)
                            val rj = RealVector.sub (rv, j)
                            val rp = RealVector.tabulate (mPens, fn k => if k = j then Real.min (hiJ, rj + h) else RealVector.sub (rv, k))
                            val rm = RealVector.tabulate (mPens, fn k => if k = j then Real.max (loJ, rj - h) else RealVector.sub (rv, k))
                            val denom = RealVector.sub (rp, j) - RealVector.sub (rm, j)
                            val g =
                              if denom <= 1.0e~12 then 0.0
                              else (#1 (evalAtRho (rp, false)) - #1 (evalAtRho (rm, false))) / denom
                          in
                            RealArray.update (gArr, j, g);
                            loop (j + 1)
                          end
                      val () = loop 0
                    in
                      T.fromRealVector ([mPens], RealArray.vector gArr)
                    end
                end

              fun projGradInf (rv : RealVector.vector) : real =
                let
                  val gVec = T.toRealVector (outerGrad (T.fromRealVector ([mPens], rv)))
                  fun loop (j, mx) =
                    if j >= mPens then mx
                    else
                      let
                        val rj = RealVector.sub (rv, j)
                        val loJ = Vector.sub (lowerV, j)
                        val hiJ = Vector.sub (upperV, j)
                        val gj = RealVector.sub (gVec, j)
                        val pg =
                          if (rj <= loJ + 1.0e~12 andalso gj >= 0.0)
                             orelse (rj >= hiJ - 1.0e~12 andalso gj <= 0.0) then 0.0
                          else Real.abs gj
                      in
                        loop (j + 1, Real.max (mx, pg))
                      end
                in
                  loop (0, 0.0)
                end

              val gradStopTol = 1.0e~7
              val gradCertTol = if criterion = CritReml then 1.0e~6 else 1.0e~5

              val optRes =
                SOME (TensorOptimize.lbfgsB {
                  objective = outerObj,
                  grad = outerGrad,
                  initial = T.fromRealVector ([mPens], startRho),
                  lower = lowerOptV,
                  upper = upperOptV,
                  historySize = 10,
                  gradTol = gradStopTol,
                  stepTol = 1.0e~12,
                  maxIter = maxIter
                })
                handle MathError.Error _ => NONE
                     | TensorError.TensorError _ => NONE

              val (bestRho, optConv, optIters) =
                case (!bestRef, optRes) of
                  (SOME (rBest, bestObj, _), SOME res) =>
                    let
                      val rOpt = T.toRealVector (#params res)
                      val fOpt = #objective res
                    in
                      if Real.isFinite fOpt andalso fOpt <= bestObj + 1.0e~12 then
                        let
                          val cv = #converged res andalso (criterion <> CritReml orelse projGradInf rOpt <= gradCertTol)
                        in
                          (rOpt, cv, #iterations res)
                        end
                      else
                        (rBest, false, #iterations res)
                    end
                | (SOME (rBest, _, _), NONE) => (rBest, false, !evalCountRef)
                | (NONE, SOME res) =>
                    let
                      val rOpt = T.toRealVector (#params res)
                      val cv = #converged res andalso (criterion <> CritReml orelse projGradInf rOpt <= gradCertTol)
                    in
                      (rOpt, cv, #iterations res)
                    end
                | (NONE, NONE) => (startRho, false, !evalCountRef)

              (* Fallback polish if L-BFGS-B did not converge and budget remains *)
              val (finalRho, finalConv, extraIters) =
                if optConv then (bestRho, true, optIters)
                else if optIters >= maxIter then
                  (case (!bestRef, optRes) of
                     (NONE, NONE) => StatsError.fail (StatsError.ConvergenceFailure, "GAM outer smoothing optimization failed")
                   | _ => (bestRho, false, optIters))
                else
                  let
                    val remBudget = maxIter - optIters
                    val polishOpt =
                      SOME (TensorOptimize.lbfgsB {
                        objective = outerObj,
                        grad = outerGrad,
                        initial = T.fromRealVector ([mPens], bestRho),
                        lower = lowerOptV,
                        upper = upperOptV,
                        historySize = 10,
                        gradTol = gradStopTol,
                        stepTol = 1.0e~12,
                        maxIter = remBudget
                      })
                      handle MathError.Error _ => NONE
                           | TensorError.TensorError _ => NONE
                    val (pRho, pConv, pIters) =
                      case (!bestRef, polishOpt) of
                        (SOME (rBest, bestObj, _), SOME res) =>
                          let
                            val rOpt = T.toRealVector (#params res)
                            val fOpt = #objective res
                          in
                            if Real.isFinite fOpt andalso fOpt <= bestObj + 1.0e~12 then
                              (rOpt, #converged res andalso (criterion <> CritReml orelse projGradInf rOpt <= gradCertTol), optIters + #iterations res)
                            else
                              (rBest, false, optIters + #iterations res)
                          end
                      | (SOME (rBest, _, _), NONE) => (rBest, false, optIters)
                      | (NONE, SOME res) =>
                          let val rOpt = T.toRealVector (#params res)
                          in (rOpt, #converged res andalso (criterion <> CritReml orelse projGradInf rOpt <= gradCertTol), optIters + #iterations res) end
                      | (NONE, NONE) => (bestRho, false, optIters)
                  in
                    if pConv orelse pIters >= maxIter then (pRho, pConv, pIters)
                    else
                      let
                        val nmBudget = maxIter - pIters
                        val nmRes =
                          SOME (Optimize.nelderMead {
                            objective = fn v =>
                              let
                                val rv = RealVector.tabulate (mPens, fn j =>
                                  clamp (Vector.sub (lowerV, j), Vector.sub (upperV, j), Vector.sub (v, j)))
                              in #1 (evalAtRho (rv, true)) end,
                            initial = Vector.tabulate (mPens, fn j => RealVector.sub (pRho, j)),
                            step = Vector.tabulate (mPens, fn _ => 0.5),
                            tol = 1.0e~7,
                            maxIter = nmBudget
                          })
                          handle MathError.Error _ => NONE
                      in
                        case (!bestRef, nmRes) of
                          (SOME (rBest, bestObj, _), SOME nm) =>
                            let
                              val rNm = RealVector.tabulate (mPens, fn j =>
                                clamp (Vector.sub (lowerV, j), Vector.sub (upperV, j), Vector.sub (#params nm, j)))
                              val candRho =
                                if Real.isFinite (#objective nm) andalso #objective nm <= bestObj + 1.0e~12 then rNm
                                else rBest
                              val totalIt = pIters + #iterations nm
                              val nmConv = #converged nm
                                           andalso (Real.isFinite (#objective nm) andalso #objective nm <= bestObj + 1.0e~12)
                                           andalso (criterion <> CritReml orelse projGradInf candRho <= gradCertTol)
                            in
                              (candRho, nmConv, totalIt)
                            end
                        | (SOME (rBest, _, _), NONE) => (rBest, false, pIters)
                        | (NONE, SOME nm) =>
                            let
                              val rNm = RealVector.tabulate (mPens, fn j =>
                                clamp (Vector.sub (lowerV, j), Vector.sub (upperV, j), Vector.sub (#params nm, j)))
                              val nmConv = #converged nm andalso (criterion <> CritReml orelse projGradInf rNm <= gradCertTol)
                            in
                              (rNm, nmConv, pIters + #iterations nm)
                            end
                        | (NONE, NONE) =>
                            (case (optRes, polishOpt) of
                               (NONE, NONE) => StatsError.fail (StatsError.ConvergenceFailure, "GAM outer smoothing optimization failed")
                             | _ => (pRho, false, pIters))
                      end
                  end

              val finalLam = Vector.tabulate (mPens, fn j =>
                Math.exp (clamp (Vector.sub (lowerV, j), Vector.sub (upperV, j), RealVector.sub (finalRho, j))))
              val finalOut = runPirls (effFam, el, n, pTotal, xFull, y, weightsOpt, offsetOpt, smooths,
                                       finalLam, maxIter, tol, !lastBetaRef, true)
            in
              (finalLam, finalOut, ubreScale, finalItersWith (optIters, extraIters, #iterations finalOut), finalConv andalso #converged finalOut)
            end
    end
  and finalItersWith (_, extraIters, pirlsIters) = extraIters + pirlsIters

  (* ---- Main Entry Point: fitGam ---- *)

  fun fitGam {family : Glm.family, link : Glm.link, y : Tensor.f64,
              xParametric : Tensor.f64 option, parametricNames : string vector option,
              smooths : smooth_spec list, weights : Tensor.f64 option, offset : Tensor.f64 option,
              criterion : criterion, fixedLambda : real list option,
              maxIter : int, tol : real, alpha : real} : gam_fit =
    translateBoundary (fn () =>
      let
        val () =
          if not (Real.isFinite alpha) orelse alpha <= 0.0 orelse alpha >= 1.0 then
            StatsError.fail (StatsError.InvalidConfig, "alpha must lie in (0, 1)")
          else if not (Real.isFinite tol) orelse tol <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "tol must be finite and > 0")
          else if maxIter <= 0 then
            StatsError.fail (StatsError.InvalidConfig, "maxIter must be >= 1")
          else if maxIter > #maxIter lim then
            StatsError.fail (StatsError.LimitExceeded, "maxIter exceeds maxIter limit")
          else ()
        val el = resolveLink (family, link)
        val (n, yv) = check1D ("y", y)
        val () =
          if n <= 0 then StatsError.fail (StatsError.EmptyData, "y must be non-empty")
          else if n > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "n exceeds maxSamples limit")
          else ()

        (* Validate weights and offset *)
        val weightsOpt =
          case weights of
            NONE => NONE
          | SOME wt =>
              let
                val (nw, wv) = check1D ("weights", wt)
                val () =
                  if nw <> n then StatsError.fail (StatsError.ShapeMismatch, "weights length does not match y")
                  else ()
                fun chk (i, hasPos) =
                  if i >= n then
                    if not hasPos then StatsError.fail (StatsError.InvalidInput, "at least one weight must be positive")
                    else ()
                  else
                    let val wi = RealVector.sub (wv, i)
                    in if wi < 0.0 then StatsError.fail (StatsError.InvalidInput, "weights must be non-negative")
                       else chk (i + 1, hasPos orelse wi > 0.0) end
                val () = chk (0, false)
              in SOME wv end
        val nEff =
          case weightsOpt of
            NONE => n
          | SOME wv => RealVector.foldl (fn (wi, c) => if wi > 0.0 then c + 1 else c) 0 wv
        val offsetOpt =
          case offset of
            NONE => NONE
          | SOME ot =>
              let val (no, ov) = check1D ("offset", ot)
                  val () = if no <> n then StatsError.fail (StatsError.ShapeMismatch, "offset length does not match y") else ()
              in SOME ov end

        (* Validate family domain of y *)
        val () =
          case family of
            Glm.FamNegBin (SOME th) =>
              if not (Real.isFinite th) orelse th <= 0.0 then
                StatsError.fail (StatsError.InvalidDistribution, "NegativeBinomial theta must be finite and > 0")
              else ()
          | Glm.FamTweedie p =>
              if not (Real.isFinite p) orelse p <= 1.0 orelse Real.== (p, 2.0) then
                StatsError.fail (StatsError.InvalidDistribution, "Tweedie power p must satisfy 1 < p < 2 or p > 2")
              else ()
          | _ => ()
        val () =
          let
            fun chkY i =
              if i >= n then ()
              else
                let val yi = RealVector.sub (yv, i)
                in
                  (case family of
                     Glm.FamGaussian => ()
                   | Glm.FamBinomial => if yi < 0.0 orelse yi > 1.0 then StatsError.fail (StatsError.InvalidInput, "Binomial y must lie in [0, 1]") else ()
                   | Glm.FamQuasiBinomial => if yi < 0.0 orelse yi > 1.0 then StatsError.fail (StatsError.InvalidInput, "QuasiBinomial y must lie in [0, 1]") else ()
                   | Glm.FamPoisson => if yi < 0.0 then StatsError.fail (StatsError.InvalidInput, "Poisson y must be >= 0") else ()
                   | Glm.FamQuasiPoisson => if yi < 0.0 then StatsError.fail (StatsError.InvalidInput, "QuasiPoisson y must be >= 0") else ()
                   | Glm.FamNegBin _ => if yi < 0.0 then StatsError.fail (StatsError.InvalidInput, "NegativeBinomial y must be >= 0") else ()
                   | Glm.FamGamma => if yi <= 0.0 then StatsError.fail (StatsError.InvalidInput, "Gamma y must be > 0") else ()
                   | Glm.FamInverseGaussian => if yi <= 0.0 then StatsError.fail (StatsError.InvalidInput, "InverseGaussian y must be > 0") else ()
                   | Glm.FamTweedie p =>
                       if p > 2.0 andalso yi <= 0.0 then StatsError.fail (StatsError.InvalidInput, "Tweedie (p > 2) requires y > 0")
                       else if yi < 0.0 then StatsError.fail (StatsError.InvalidInput, "Tweedie (1 < p < 2) requires y >= 0")
                       else ()
                   | _ => ());
                  chkY (i + 1)
                end
          in chkY 0 end

        (* Build parametric design matrix *)
        val (hasAutoIntercept, pParam, xpVec, pNames) =
          case xParametric of
            NONE =>
              let
                val () =
                  case parametricNames of
                    NONE => ()
                  | SOME nm =>
                      if Vector.length nm <> 1 then
                        StatsError.fail (StatsError.ShapeMismatch, "parametricNames length must match 1 auto-intercept column")
                      else ()
                val names = Option.getOpt (parametricNames, Vector.fromList ["(Intercept)"])
              in
                (true, 1, RealVector.tabulate (n, fn _ => 1.0), names)
              end
          | SOME xp =>
              let
                val (nx, px) =
                  case T.shape xp of
                    [r, c] => (r, c)
                  | _ => StatsError.fail (StatsError.ShapeMismatch, "xParametric must be a 2-D [n, p] tensor")
                val () =
                  if nx <> n then StatsError.fail (StatsError.ShapeMismatch, "xParametric row count does not match y")
                  else if px > #maxFeatures lim then StatsError.fail (StatsError.LimitExceeded, "xParametric features exceed limit")
                  else if px = 0 andalso null smooths then StatsError.fail (StatsError.EmptyData, "model must have at least one parametric or smooth term")
                  else ()
                val xv = T.toRealVector (T.contiguous xp)
                val () = checkFiniteVec ("xParametric", xv)
                val names =
                  case parametricNames of
                    NONE => Vector.tabulate (px, fn j => "x" ^ Int.toString j)
                  | SOME nm =>
                      if Vector.length nm <> px then
                        StatsError.fail (StatsError.ShapeMismatch, "parametricNames length must match xParametric columns")
                      else nm
              in
                (false, px, xv, names)
              end

        (* Check rank of parametric design using column-equilibrated weighted pivoted QR *)
        val (paramRank, aliasedParam) =
          if pParam = 0 then (0, Vector.fromList [])
          else
            let
              fun wAt i = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
              val colNorms = RealVector.tabulate (pParam, fn j =>
                let
                  fun s (i, acc) =
                    if i >= n then Math.sqrt acc
                    else
                      let val wi = wAt i
                      in if wi <= 0.0 then s (i + 1, acc)
                         else let val v = RealVector.sub (xpVec, i * pParam + j)
                              in s (i + 1, acc + wi * v * v) end end
                in s (0, 0.0) end)
              val xEq = RealVector.tabulate (n * pParam, fn idx =>
                let
                  val i = idx div pParam
                  val j = idx mod pParam
                  val wi = wAt i
                  val cj = RealVector.sub (colNorms, j)
                in
                  if wi <= 0.0 orelse cj <= 0.0 then 0.0
                  else Math.sqrt wi * RealVector.sub (xpVec, idx) / cj
                end)
              val {r, perm, ...} = L.qrPivoted {mode = L.QrReduced} (T.fromRealVector ([n, pParam], xEq))
              val rv = T.toRealVector r
              val permV = T.toVector perm
              val r00 = Real.abs (RealVector.sub (rv, 0))
              val rTol = Real.max (1.0e~12, Real.fromInt (Int.max (n, pParam)) * 2.220446049250313e~14)
              val kMax = Int.min (n, pParam)
              val rk =
                if Real.== (r00, 0.0) then 0
                else
                  let
                    fun cnt j =
                      if j >= kMax then kMax
                      else
                        let val origC = Int64.toInt (Vector.sub (permV, j))
                        in
                          if RealVector.sub (colNorms, origC) <= 0.0
                             orelse Real.abs (RealVector.sub (rv, j * pParam + j)) <= rTol * r00 then j
                          else cnt (j + 1)
                        end
                  in cnt 0 end
              val alArr = Array.array (pParam, true)
              val () =
                let fun m j = if j >= rk then () else (Array.update (alArr, Int64.toInt (Vector.sub (permV, j)), false); m (j + 1))
                in m 0 end
            in
              (rk, Array.vector alArr)
            end

        (* Build all smooth bases & penalties *)
        fun buildAllSmooths ([], curCol, accBuilt, accMats) = (curCol, List.rev accBuilt, List.rev accMats)
          | buildAllSmooths (sp :: rest, curCol, accBuilt, accMats) =
              let
                val (sb, matV) =
                  case sp of
                    Bspline {name, x, k, degree, penaltyOrder} =>
                      buildBspline (name, x, k, degree, penaltyOrder, n, curCol)
                  | Cubic {name, x, k} =>
                      buildCubic (name, x, k, n, curCol)
                  | Natural {name, x, k} =>
                      buildNatural (name, x, k, n, curCol)
                  | ThinPlate {name, x, k, m} =>
                      buildThinPlate (name, x, k, m, n, curCol)
                  | TensorProd {name, x1, x2, k1, k2} =>
                      buildTensorProd (name, x1, x2, k1, k2, n, curCol)
              in
                buildAllSmooths (rest, curCol + #colCount sb, sb :: accBuilt, matV :: accMats)
              end
        val (pTotal, builtSmooths, smoothMats) = buildAllSmooths (smooths, pParam, [], [])
        val () =
          if pTotal > #maxFeatures lim then
            StatsError.fail (StatsError.LimitExceeded, "total GAM basis dimension exceeds maxFeatures")
          else ()

        (* Assemble full [n, pTotal] matrix X (zeroing aliased parametric columns so estimates match coefTable) *)
        val xArr = RealArray.array (n * pTotal, 0.0)
        val () =
          let
            fun copyParam i =
              if i >= n then ()
              else
                let
                  fun cp j =
                    if j >= pParam then ()
                    else
                      (if Vector.sub (aliasedParam, j) then ()
                       else RealArray.update (xArr, i * pTotal + j, RealVector.sub (xpVec, i * pParam + j));
                       cp (j + 1))
                in cp 0; copyParam (i + 1) end
            fun copySmooths ([], []) = ()
              | copySmooths (sb :: sbs, mat :: ms) =
                  let
                    val cs = #colStart sb
                    val cc = #colCount sb
                    fun cpRow i =
                      if i >= n then ()
                      else
                        let
                          fun cpCol j =
                            if j >= cc then ()
                            else (RealArray.update (xArr, i * pTotal + cs + j, RealVector.sub (mat, i * cc + j)); cpCol (j + 1))
                        in cpCol 0; cpRow (i + 1) end
                  in cpRow 0; copySmooths (sbs, ms) end
              | copySmooths _ = ()
          in
            copyParam 0; copySmooths (builtSmooths, smoothMats)
          end
        val xFull = RealArray.vector xArr

        val smoothNullDim = List.foldl (fn (sb, a) => a + (#colCount sb - #penRank sb)) 0 builtSmooths
        val nullSpaceDim = paramRank + smoothNullDim

        (* Solve model (with outer theta loop if FamNegBin NONE) *)
        val (effFam, thetaOpt, lambdas, out, ubreScale, totalIters, conv) =
          (case family of
            Glm.FamNegBin NONE =>
              let
                val (lam0, outPois, _, it0, _) =
                  fitForFamily (Glm.FamPoisson, el, n, nEff, pParam, pTotal, nullSpaceDim,
                                xFull, yv, weightsOpt, offsetOpt, builtSmooths, criterion,
                                fixedLambda, maxIter, tol)
                fun wAt i = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
                val thetaMom =
                  let
                    val mu0 = #mu outPois
                    fun loop (i, num, den) =
                      if i >= n then (num, den)
                      else
                        let val wi = wAt i val yi = RealVector.sub (yv, i) val mui = RealVector.sub (mu0, i) val d = yi - mui
                        in loop (i + 1, num + wi * mui * mui, den + wi * (d * d - mui)) end
                    val (num, den) = loop (0, 0.0, 0.0)
                  in if den <= 1.0e~6 then 10.0 else clamp (1.0e~3, 1.0e4, num / den) end
                val th0 = fitNegBinTheta (n, yv, #mu outPois, weightsOpt, thetaMom)
                fun altLoop (k, thCur, itAcc, outPrev, lamPrev) =
                  let
                    val (lamN, outN, ubS, itN, cvN) =
                      fitForFamily (Glm.FamNegBin (SOME thCur), el, n, nEff, pParam, pTotal, nullSpaceDim,
                                    xFull, yv, weightsOpt, offsetOpt, builtSmooths, criterion,
                                    fixedLambda, maxIter, tol)
                    val thNext = fitNegBinTheta (n, yv, #mu outN, weightsOpt, thCur)
                    val llPrev = negBinLogLikTheta (n, yv, #mu outPrev, weightsOpt, thCur)
                    val llNext = negBinLogLikTheta (n, yv, #mu outN, weightsOpt, thNext)
                    val relTh = Real.abs (thNext - thCur) / (1.0 + thNext)
                    val relAlpha = Real.abs (1.0 / thNext - 1.0 / thCur) / (1.0 + 1.0 / thNext)
                    val relLl = Real.abs (llNext - llPrev) / (1.0 + Real.abs llNext)
                    val thConv = relTh <= 1.0e~5 orelse (thCur >= 1.0e6 andalso thNext >= 1.0e6 andalso relAlpha <= 1.0e~6)
                    val outerThetaConv = thConv andalso relLl <= 1.0e~7 andalso cvN
                  in
                    if outerThetaConv orelse k + 1 >= maxIter then
                      let
                        val (lamF, outF, ubSF, itF, cvF) =
                          fitForFamily (Glm.FamNegBin (SOME thNext), el, n, nEff, pParam, pTotal, nullSpaceDim,
                                        xFull, yv, weightsOpt, offsetOpt, builtSmooths, criterion,
                                        fixedLambda, maxIter, tol)
                      in
                        (Glm.FamNegBin (SOME thNext), SOME thNext, lamF, outF, ubSF, itAcc + itN + itF, outerThetaConv andalso cvF)
                      end
                    else altLoop (k + 1, thNext, itAcc + itN, outN, lamN)
                  end
              in
                altLoop (0, th0, it0, outPois, lam0)
              end
          | Glm.FamNegBin (SOME th) =>
              let val (l, oRes, uS, its, cv) =
                    fitForFamily (family, el, n, nEff, pParam, pTotal, nullSpaceDim,
                                  xFull, yv, weightsOpt, offsetOpt, builtSmooths, criterion,
                                  fixedLambda, maxIter, tol)
              in (family, SOME th, l, oRes, uS, its, cv) end
          | _ =>
              let val (l, oRes, uS, its, cv) =
                    fitForFamily (family, el, n, nEff, pParam, pTotal, nullSpaceDim,
                                  xFull, yv, weightsOpt, offsetOpt, builtSmooths, criterion,
                                  fixedLambda, maxIter, tol)
              in (family, NONE, l, oRes, uS, its, cv) end)

        val edf = #edf out
        val dfResid = Real.max (0.0, Real.fromInt nEff - edf)
        val scale =
          if isKnownScaleFamily effFam then 1.0
          else if dfResid > 1.0e~6 then
            (case effFam of
               Glm.FamGaussian => #deviance out / dfResid
             | _ => #pearsonChi2 out / dfResid)
          else 1.0

        (* Influence matrix F = (X^T W X + S_lambda)^{-1} X^T W X *)
        val fMat =
          if RealVector.length (#rMat out) > 0 andalso RealVector.length (#q1Mat out) > 0 then
            let
              val q1Ten = T.fromRealVector ([n, pTotal], #q1Mat out)
              val rTen = T.fromRealVector ([pTotal, pTotal], #rMat out)
              val q1tq1 = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = q1Ten, b = q1Ten, beta = 0.0, c = NONE}
              val q1tq1R = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = q1tq1, b = rTen, beta = 0.0, c = NONE}
              val fTen = L.solveTriangular {uplo = L.Upper, trans = B.NoTrans, unitDiag = false} (rTen, q1tq1R)
            in
              T.toRealVector fTen
            end
          else
            let
              val sw = #sqrtW out
              val xwTen = T.fromRealVector ([n, pTotal], RealVector.tabulate (n * pTotal, fn idx =>
                RealVector.sub (sw, idx div pTotal) * RealVector.sub (xFull, idx)))
              val xtwx = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = xwTen, b = xwTen, beta = 0.0, c = NONE}
              val hInvT = T.fromRealVector ([pTotal, pTotal], #hInv out)
            in
              T.toRealVector (B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = hInvT, b = xtwx, beta = 0.0, c = NONE})
            end

        (* Bayesian posterior covariance V_beta = (X^T W X + S_lambda)^{-1} * scale *)
        val vb = RealVector.map (fn v => scale * v) (#hInv out)

        (* Null deviance (intercept-only model) *)
        val nullDeviance =
          let
            val xOnes = RealVector.tabulate (n, fn _ => 1.0)
            val nullOut = runPirls (effFam, el, n, 1, xOnes, yv, weightsOpt, offsetOpt,
                                    [], Vector.fromList [], Int.max (100, maxIter), tol, NONE, false)
          in #deviance nullOut end

        val crits = computeCriteria (effFam, nEff, nullSpaceDim, ubreScale, builtSmooths, lambdas, out)
        val ll = gamLogLik (effFam, el, n, nEff, yv, #eta out, #mu out, weightsOpt, #deviance out)
        val effDfForIc =
          case effFam of
            Glm.FamGaussian => edf + 1.0
          | Glm.FamGamma => edf + 1.0
          | Glm.FamInverseGaussian => edf + 1.0
          | Glm.FamTweedie _ => edf + 1.0
          | Glm.FamNegBin _ =>
              (case family of Glm.FamNegBin NONE => edf + 1.0 | _ => edf)
          | _ => edf
        val aic = if Real.isFinite ll then ~2.0 * ll + 2.0 * effDfForIc else nan
        val bic = if Real.isFinite ll then ~2.0 * ll + Math.ln (Real.fromInt nEff) * effDfForIc else nan
      in
        {
          family = effFam,
          effLink = el,
          n = n,
          nEff = nEff,
          pParam = pParam,
          pTotal = pTotal,
          nullSpaceDim = nullSpaceDim,
          paramNames = pNames,
          hasAutoIntercept = hasAutoIntercept,
          xFull = xFull,
          y = yv,
          weights = weightsOpt,
          offset = offsetOpt,
          smooths = builtSmooths,
          beta = #beta out,
          aliasedParam = aliasedParam,
          vb = vb,
          fMat = fMat,
          mu = #mu out,
          eta = #eta out,
          lambdas = lambdas,
          theta = thetaOpt,
          scale = scale,
          edf = edf,
          dfResid = dfResid,
          deviance = #deviance out,
          nullDeviance = nullDeviance,
          pearsonChi2 = #pearsonChi2 out,
          gcv = #gcv crits,
          ubre = #ubre crits,
          reml = #reml crits,
          logLik = ll,
          aic = aic,
          bic = bic,
          iterations = totalIters,
          converged = conv,
          alpha = alpha
        }
      end)

  (* ---- Inference, Significance & Prediction ---- *)

  fun effectiveDf (fit : gam_fit) : real = #edf fit

  fun summary (fit : gam_fit) =
    let
      val nd = #nullDeviance fit
      val d = #deviance fit
      val devExp = if nd > 0.0 then 1.0 - d / nd else 0.0
    in
      {
        n = #n fit,
        edf = #edf fit,
        dfResid = #dfResid fit,
        deviance = d,
        nullDeviance = nd,
        devianceExplained = devExp,
        scale = #scale fit,
        gcv = #gcv fit,
        ubre = #ubre fit,
        reml = #reml fit,
        logLik = #logLik fit,
        aic = #aic fit,
        bic = #bic fit,
        iterations = #iterations fit,
        converged = #converged fit
      }
    end

  fun coefTable (fit : gam_fit) : Regression.coef_row vector =
    translateBoundary (fn () =>
      let
        val pParam = #pParam fit
        val pTotal = #pTotal fit
        val useT = not (isKnownScaleFamily (#family fit))
        val dfR = #dfResid fit
        val alpha = #alpha fit
        val crit =
          if useT andalso dfR > 1.0e~6 then Dist.quantile (Dist.StudentT {df = dfR}) (1.0 - 0.5 * alpha)
          else Dist.quantile stdNormal (1.0 - 0.5 * alpha)
      in
        Vector.tabulate (pParam, fn j =>
          if Vector.sub (#aliasedParam fit, j) then
            {name = Vector.sub (#paramNames fit, j), estimate = 0.0, se = 0.0, stat = 0.0,
             pValue = 1.0, ciLo = 0.0, ciHi = 0.0, aliased = true}
          else
            let
              val est = RealVector.sub (#beta fit, j)
              val se = Math.sqrt (Real.max (0.0, RealVector.sub (#vb fit, j * pTotal + j)))
              val stat =
                if se > 0.0 then est / se
                else if Real.== (est, 0.0) then 0.0
                else if est > 0.0 then Real.posInf
                else Real.negInf
              val pVal =
                if not (Real.isFinite stat) then 0.0
                else if useT andalso dfR > 1.0e~6 then
                  2.0 * Dist.sf (Dist.StudentT {df = dfR}) (Real.abs stat)
                else 2.0 * Dist.sf stdNormal (Real.abs stat)
            in
              {
                name = Vector.sub (#paramNames fit, j),
                estimate = est,
                se = se,
                stat = stat,
                pValue = clamp (0.0, 1.0, pVal),
                ciLo = est - crit * se,
                ciHi = est + crit * se,
                aliased = false
              }
            end)
      end)

  fun smoothTable (fit : gam_fit) : smooth_row vector =
    translateBoundary (fn () =>
      let
        val n = #n fit
        val pTotal = #pTotal fit
        val fMat = #fMat fit
        val vb = #vb fit
        val beta = #beta fit
        val xFull = #xFull fit
        val dfR = #dfResid fit
        val useF = not (isKnownScaleFamily (#family fit)) andalso dfR > 1.0e~6
        val lambdas = #lambdas fit

        (* Diagonal of F and F^2 *)
        fun diagF2 j =
          let
            fun sumK (k, acc) =
              if k >= pTotal then acc
              else sumK (k + 1, acc + RealVector.sub (fMat, j * pTotal + k) * RealVector.sub (fMat, k * pTotal + j))
          in sumK (0, 0.0) end

        fun buildRows ([], _, acc) = Vector.fromList (List.rev acc)
          | buildRows (sb :: rest, lIdx, acc) =
              let
                val cs = #colStart sb
                val cc = #colCount sb
                val nPens = length (#penalties sb)
                val lamVec = Vector.tabulate (nPens, fn k => Vector.sub (lambdas, lIdx + k))
                fun sumEdf (k, edfAcc, edf1Acc) =
                  if k >= cc then (edfAcc, edf1Acc)
                  else
                    let
                      val j = cs + k
                      val fjj = RealVector.sub (fMat, j * pTotal + j)
                      val f2jj = diagF2 j
                    in sumEdf (k + 1, edfAcc + fjj, edf1Acc + (2.0 * fjj - f2jj)) end
                val (edfRaw, edf1Raw) = sumEdf (0, 0.0, 0.0)
                val edfS = Real.max (0.0, edfRaw)
                val refDfRaw = clamp (0.0, Real.fromInt cc, edf1Raw)

                (* Extract X_s [n, cc], beta_s [cc], V_s [cc, cc] *)
                val xsTen = T.fromRealVector ([n, cc], RealVector.tabulate (n * cc, fn idx =>
                  let val i = idx div cc val j = idx mod cc
                  in RealVector.sub (xFull, i * pTotal + cs + j) end))
                val bsTen = T.fromRealVector ([cc], RealVector.tabulate (cc, fn j => RealVector.sub (beta, cs + j)))
                val vsTen = T.fromRealVector ([cc, cc], symMatVec (cc, RealVector.tabulate (cc * cc, fn idx =>
                  let val r = idx div cc val c = idx mod cc
                  in RealVector.sub (vb, (cs + r) * pTotal + (cs + c)) end)))

                (* Wood (2013): R_s from QR(X_s), B_s = R_s V_s R_s^T *)
                val {r = rSTen, ...} = L.qr {mode = L.QrReduced} xsTen
                val kR = Int.min (n, cc)
                val rSub = T.slice (rSTen, [T.Range {start = SOME 0, stop = SOME kR, step = SOME 1}, T.All])
                val rBs = B.mv (rSub, bsTen)
                val rVs = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = rSub, b = vsTen, beta = 0.0, c = NONE}
                val bSTen = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = rVs, b = rSub, beta = 0.0, c = NONE}
                val {values = bEvT, vectors = bVecsT} = L.eigh {uplo = L.Lower} bSTen
                val bEvs = T.toRealVector bEvT
                val zTen = B.mv (T.transpose2d bVecsT, rBs)
                val zVec = T.toRealVector zTen

                (* Sort eigenvalues descending (eigh returns ascending, so forward cons yields descending in O(k)) *)
                val maxD = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 bEvs
                val dTol = if maxD > 0.0 then 1.0e~10 * maxD else 0.0
                val descPos =
                  let
                    fun collect (i, acc) =
                      if i >= kR then acc
                      else if RealVector.sub (bEvs, i) > dTol then collect (i + 1, i :: acc)
                      else collect (i + 1, acc)
                  in Vector.fromList (collect (0, [])) end
                val nPos = Vector.length descPos
                val refDf = Real.min (Real.fromInt nPos, Real.max (1.0e~6, refDfRaw))
                val (trStat, effRefDf) =
                  if nPos = 0 orelse maxD <= 0.0 then (0.0, 1.0)
                  else
                    let
                      val kInt = Int.min (nPos, Real.floor refDf)
                      val frac = if kInt >= nPos then 0.0 else refDf - Real.fromInt kInt
                      fun sumTop (pos, acc) =
                        if pos >= kInt then acc
                        else
                          let
                            val idx = Vector.sub (descPos, pos)
                            val zi = RealVector.sub (zVec, idx)
                            val di = RealVector.sub (bEvs, idx)
                          in sumTop (pos + 1, acc + (zi * zi) / di) end
                      val baseT = sumTop (0, 0.0)
                      val fracT =
                        if frac > 0.0 andalso kInt < nPos then
                          let
                            val idx = Vector.sub (descPos, kInt)
                            val zi = RealVector.sub (zVec, idx)
                            val di = RealVector.sub (bEvs, idx)
                          in frac * (zi * zi) / di end
                        else 0.0
                    in
                      (Real.max (0.0, baseT + fracT), Real.max (1.0e~6, refDf))
                    end
                val (stat, pVal) =
                  if trStat <= 0.0 then (0.0, 1.0)
                  else if useF then
                    let val fStat = trStat / effRefDf
                    in (fStat, clamp (0.0, 1.0, Dist.sf (Dist.FisherF {df1 = effRefDf, df2 = dfR}) fStat)) end
                  else
                    (trStat, clamp (0.0, 1.0, Dist.sf (Dist.ChiSquare {df = effRefDf}) trStat))

                val row = {
                  name = #name sb,
                  edf = edfS,
                  refDf = refDfRaw,
                  stat = stat,
                  pValue = pVal,
                  lambda = lamVec
                }
              in
                buildRows (rest, lIdx + nPens, row :: acc)
              end
      in
        buildRows (#smooths fit, 0, [])
      end)

  fun predictGam (fit : gam_fit)
                 {xParametricNew : Tensor.f64 option, smoothNew : predict_smooth list,
                  offsetNew : Tensor.f64 option, kind : string}
    : {value : Tensor.f64, se : Tensor.f64} =
    translateBoundary (fn () =>
      let
        val () =
          if kind = "response" orelse kind = "link" then ()
          else StatsError.fail (StatsError.InvalidConfig, "predictGam kind must be \"response\" or \"link\"")
        val smooths = #smooths fit
        val () =
          if length smoothNew <> length smooths then
            StatsError.fail (StatsError.ShapeMismatch, "smoothNew length must match number of fitted smooths")
          else ()
        val smoothEvals = ListPair.map (fn (sb, ps) => (#evalBasis sb) ps) (smooths, smoothNew)

        val (mOptParam, xpNewVecOpt) =
          case xParametricNew of
            NONE => (NONE, NONE)
          | SOME xp =>
              (case T.shape xp of
                 [m, p] =>
                   if p <> #pParam fit then
                     StatsError.fail (StatsError.ShapeMismatch, "xParametricNew column count does not match fitted model")
                   else
                     let val xv = T.toRealVector (T.contiguous xp)
                     in checkFiniteVec ("xParametricNew", xv); (SOME m, SOME xv) end
               | _ => StatsError.fail (StatsError.ShapeMismatch, "xParametricNew must be a 2-D [m, p] tensor"))

        val (mOptOff, offVecOpt) =
          case offsetNew of
            NONE => (NONE, NONE)
          | SOME ot =>
              let val (mo, ov) = check1D ("offsetNew", ot)
              in (SOME mo, SOME ov) end

        val m =
          case (mOptParam, smoothEvals, mOptOff) of
            (SOME mp, _, _) => mp
          | (NONE, (_, ms) :: _, _) => ms
          | (NONE, [], SOME mo) => mo
          | (NONE, [], NONE) =>
              StatsError.fail (StatsError.ShapeMismatch, "cannot infer prediction sample count when all predictors are empty")

        val () =
          if m > #maxSamples lim then
            StatsError.fail (StatsError.LimitExceeded, "prediction sample count exceeds maxSamples limit")
          else ()
        val () =
          if not (#hasAutoIntercept fit) andalso #pParam fit > 0 andalso not (Option.isSome xParametricNew) then
            StatsError.fail (StatsError.ShapeMismatch, "xParametricNew is required when fitGam was given xParametric")
          else ()
        val () =
          List.app (fn (_, ms) =>
            if ms <> m then StatsError.fail (StatsError.ShapeMismatch, "smoothNew sample counts do not match") else ()) smoothEvals
        val () =
          case mOptOff of
            NONE => ()
          | SOME mo => if mo <> m then StatsError.fail (StatsError.ShapeMismatch, "offsetNew length does not match sample count") else ()
      in
        if m = 0 then
          {value = T.fromRealVector ([0], RealVector.fromList []),
           se = T.fromRealVector ([0], RealVector.fromList [])}
        else
          let
            val pParam = #pParam fit
            val pTotal = #pTotal fit
            val xNewArr = RealArray.array (m * pTotal, 0.0)
            val () =
              case xpNewVecOpt of
                NONE =>
                  if #hasAutoIntercept fit then
                    let fun fill i = if i >= m then () else (RealArray.update (xNewArr, i * pTotal, 1.0); fill (i + 1))
                    in fill 0 end
                  else ()
              | SOME xpv =>
                  let
                    fun fillRow i =
                      if i >= m then ()
                      else
                        let fun fillCol j =
                              if j >= pParam then ()
                              else (RealArray.update (xNewArr, i * pTotal + j, RealVector.sub (xpv, i * pParam + j)); fillCol (j + 1))
                        in fillCol 0; fillRow (i + 1) end
                  in fillRow 0 end

            val () =
              let
                fun copyS ([], []) = ()
                  | copyS (sb :: sbs, (mat, _) :: ms) =
                      let
                        val cs = #colStart sb
                        val cc = #colCount sb
                        fun cpRow i =
                          if i >= m then ()
                          else
                            let fun cpCol j =
                                  if j >= cc then ()
                                  else (RealArray.update (xNewArr, i * pTotal + cs + j, RealVector.sub (mat, i * cc + j)); cpCol (j + 1))
                            in cpCol 0; cpRow (i + 1) end
                      in cpRow 0; copyS (sbs, ms) end
                  | copyS _ = ()
              in copyS (smooths, smoothEvals) end

            val xNewVec = RealArray.vector xNewArr
            val xNewTen = T.fromRealVector ([m, pTotal], xNewVec)
            val etaTen = B.mv (xNewTen, T.fromRealVector ([pTotal], #beta fit))
            val etaRaw = T.toRealVector etaTen
            val etaVec =
              case offVecOpt of
                NONE => etaRaw
              | SOME ov => RealVector.tabulate (m, fn i => RealVector.sub (etaRaw, i) + RealVector.sub (ov, i))
            val vbTen = T.fromRealVector ([pTotal, pTotal], #vb fit)
            val xvTen = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = xNewTen, b = vbTen, beta = 0.0, c = NONE}
            val xvVec = T.toRealVector xvTen
            val seEta = RealVector.tabulate (m, fn i =>
              let
                val off = i * pTotal
                fun dot (j, acc) = if j >= pTotal then acc else dot (j + 1, acc + RealVector.sub (xvVec, off + j) * RealVector.sub (xNewVec, off + j))
              in Math.sqrt (Real.max (0.0, dot (0, 0.0))) end)
          in
            if kind = "link" then
              {value = T.fromRealVector ([m], etaVec), se = T.fromRealVector ([m], seEta)}
            else
              let
                val el = #effLink fit
                val useBinomExact = isUnitIntervalFamily (#family fit) andalso isUnitIntervalLink el
                val muArr = RealArray.array (m, 0.0)
                val seArr = RealArray.array (m, 0.0)
                fun fill i =
                  if i >= m then ()
                  else
                    let
                      val et = RealVector.sub (etaVec, i)
                      val (mui, dmu) =
                        if useBinomExact then
                          let val b = binomialEval (el, et)
                          in (#mu b, Real.abs (#dmu b)) end
                        else
                          let
                            val mVal =
                              case linkInv (el, et) of
                                SOME v => v
                              | NONE => StatsError.fail (StatsError.InvalidInput, "prediction linear predictor out of inverse-link domain")
                          in (mVal, Real.abs (linkDeriv (el, et, mVal))) end
                    in
                      RealArray.update (muArr, i, mui);
                      RealArray.update (seArr, i, dmu * RealVector.sub (seEta, i));
                      fill (i + 1)
                    end
                val () = fill 0
              in
                {value = T.fromRealVector ([m], RealArray.vector muArr), se = T.fromRealVector ([m], RealArray.vector seArr)}
              end
          end
      end)
end
