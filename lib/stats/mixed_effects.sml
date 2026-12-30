(* Linear and generalized linear mixed-effects models (`lmer` via sparse-Cholesky
   profiled REML/ML, `glmer` via PIRLS with Laplace and Adaptive Gauss-Hermite
   Quadrature) and Generalized Estimating Equations (`fitGee`).

   Implements: MIXED_EFFECTS *)
structure MixedEffects :> MIXED_EFFECTS =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure L = Lapack
  structure B = Blas
  structure S =
  struct
    type csr_mat = SparseMat.f64
    type symbolic = real SparseChol.symbolic
    type spd_factor = real SparseChol.factor
    val fromCsrReal = SparseMat.fromCsrReal
    fun analyzeSparseSpd (a : csr_mat) : symbolic =
      SparseChol.analyze SparseChol.defaultOptions a
    fun factorizeSparseSpd (sym : symbolic, a : csr_mat) : spd_factor =
      SparseChol.factorize (sym, a)
    val logDetFactor = SparseChol.logdet
    val solveFactorMat = SparseChol.solveDense
    fun solveFactor (fac : spd_factor, b : real vector) : real vector =
      let
        val n = Vector.length b
        val rv = RealVector.tabulate (n, fn i => Vector.sub (b, i))
        val sol = T.toRealVector (SparseChol.solveVec (fac, T.fromRealVector ([n], rv)))
      in
        Vector.tabulate (n, fn i => RealVector.sub (sol, i))
      end
  end

  datatype cov_struct =
      CovUnstructured
    | CovDiag
    | CovCompoundSym
    | CovAr1

  datatype random_spec =
      RandomIntercept of {
        name : string,
        group : T.i64
      }
    | RandomSlope of {
        name : string,
        group : T.i64,
        z : T.f64,
        covStruct : cov_struct,
        slopeNames : string vector option
      }
    | Nested of {
        name : string,
        groups : T.i64 list,
        z : T.f64 option,
        covStruct : cov_struct,
        slopeNames : string vector option
      }
    | Crossed of random_spec list

  datatype df_method =
      DfAsymptotic
    | DfSatterthwaite
    | DfKenwardRoger

  datatype gee_corr =
      Indep
    | Exch
    | Ar1
    | Unstruct

  type fixed_effect_row = {
    name : string,
    estimate : real,
    se : real,
    df : real option,
    stat : real,
    pValue : real,
    ciLo : real,
    ciHi : real
  }

  type var_comp_row = {
    termName : string,
    colNames : string vector,
    cov : T.f64,
    corr : T.f64,
    sd : T.f64
  }

  type random_effect_block = {
    termName : string,
    groupLabels : T.i64,
    colNames : string vector,
    estimates : T.f64,
    condVar : T.f64
  }

  (* Internal flat random-effect term descriptor after expanding `Nested` and `Crossed`. *)
  type flat_term = {
    termName : string,
    covStruct : cov_struct,
    qk : int,
    gk : int,
    colOff : int,
    thetaOff : int,
    thetaLen : int,
    nKeys : int,
    colNames : string vector,
    groupIdx : int vector,
    groupLabels : Int64.int vector,
    keyTuples : Int64.int vector vector,
    zRaw : RealVector.vector
  }

  (* Precomputed sparse CSR mapping for `A(theta) = Lambda^T (Z^T W Z) Lambda + I_q`. *)
  type block_pair = {
    blk1 : int,
    blk2 : int,
    k1 : int,
    m1 : int,
    k2 : int,
    m2 : int,
    zWz : RealVector.vector
  }

  type sparse_template = {
    q : int,
    nTerms : int,
    nBlks : int,
    blkOff : int vector,
    rowPtr : int vector,
    colIdx : int vector,
    nnzA : int,
    diagSlots : int vector,
    symbolic : S.symbolic,
    activePairs : {
      blk1 : int,
      blk2 : int,
      k1 : int,
      m1 : int,
      k2 : int,
      m2 : int,
      zWz : RealVector.vector,
      slots : int vector,
      symSlots : int vector
    } vector,
    rowTerms : {k : int, m : int} array
  }

  type lmer_fit = {
    n : int,
    p : int,
    q : int,
    reml : bool,
    alpha : real,
    tol : real,
    maxIter : int,
    x : RealVector.vector,
    y : RealVector.vector,
    yAdj : RealVector.vector,
    weights : RealVector.vector option,
    offset : RealVector.vector option,
    randomSpecs : random_spec list,
    featureNames : string vector,
    terms : flat_term vector,
    theta : RealVector.vector,
    thetaLo : RealVector.vector,
    thetaHi : RealVector.vector,
    beta : RealVector.vector,
    uMode : RealVector.vector,
    bMode : RealVector.vector,
    sigma : real,
    r2 : real,
    sumLogW : real,
    logDetA : real,
    logDetCxx : real,
    cxx : RealVector.vector,
    phiBase : RealVector.vector,
    mxMat : RealVector.vector,
    ztWx : RealVector.vector,
    ztWy : RealVector.vector,
    xtWx : RealVector.vector,
    xtWy : RealVector.vector,
    ytWy : real,
    template : sparse_template,
    fac : S.spd_factor,
    deviance : real,
    logLik : real,
    aic : real,
    bic : real,
    gradNorm : real,
    iterations : int,
    converged : bool
  }

  type glmer_fit = {
    n : int,
    p : int,
    q : int,
    family : Glm.family,
    link : Glm.link,
    nAgq : int,
    alpha : real,
    x : RealVector.vector,
    y : RealVector.vector,
    trials : RealVector.vector option,
    weights : RealVector.vector option,
    offset : RealVector.vector option,
    featureNames : string vector,
    terms : flat_term vector,
    theta : RealVector.vector,
    beta : RealVector.vector,
    uMode : RealVector.vector,
    bMode : RealVector.vector,
    condVar : RealVector.vector,
    covBeta : RealVector.vector,
    dispersion : real,
    logLik : real,
    deviance : real,
    aic : real,
    bic : real,
    iterations : int,
    converged : bool
  }

  type gee_fit = {
    n : int,
    p : int,
    nClusters : int,
    minClusterSize : int,
    maxClusterSize : int,
    mMax : int,
    family : Glm.family,
    link : Glm.link,
    corrStruct : gee_corr,
    alpha : real,
    featureNames : string vector,
    beta : RealVector.vector,
    naiveCov : RealVector.vector,
    robustCov : RealVector.vector,
    workingCorr : RealVector.vector,
    scale : real,
    alphaCorr : real option,
    qicVal : real,
    qicuVal : real,
    quasiLikVal : real,
    traceTermVal : real,
    iterations : int,
    converged : bool
  }

  val lim = StatsLimits.default
  val nan = 0.0 / 0.0
  val ln2Pi = Math.ln (2.0 * Math.pi)
  val invSqrt2Pi = 1.0 / Math.sqrt (2.0 * Math.pi)
  val sqrt2 = Math.sqrt 2.0
  val sqrt2OverPi = Math.sqrt (2.0 / Math.pi)
  val sqrtPi = Math.sqrt Math.pi
  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}

  val translateBoundary = StatsInternal.translateBoundary

  val clamp = StatsInternal.clamp

  fun safeExp x =
    if Real.isNan x then nan
    else if x > 709.78 then Real.posInf
    else if x < ~745.2 then 0.0
    else Math.exp x

  (* ---- Validation Helpers ---- *)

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

  (* ---- Dense Small Linear Algebra Helpers ---- *)

  fun symMat (p : int, v : RealVector.vector) : T.f64 =
    T.fromRealVector ([p, p], RealVector.tabulate (p * p, fn idx =>
      let val i = idx div p val j = idx mod p
      in 0.5 * (RealVector.sub (v, i * p + j) + RealVector.sub (v, j * p + i)) end))

  fun choleskyInvSym (p : int, v : RealVector.vector) : RealVector.vector =
    if p = 0 then RealVector.fromList []
    else
      let
        val mT = symMat (p, v)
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
            val maxEv = RealVector.foldl (fn (x, mx) => Real.max (mx, Real.abs x)) 0.0 vals
            val tol = if maxEv <= 0.0 then 1.0e~12 else 1.0e~12 * maxEv
            val invDiag = RealVector.map (fn ev => if ev > tol then 1.0 / ev else 0.0) vals
            val scaled = T.mul (vectors, T.fromRealVector ([1, p], invDiag))
            val invT = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0,
                               a = scaled, b = vectors, beta = 0.0, c = NONE}
          in
            T.toRealVector invT
          end
      end

  fun solveSymSpdDamped (p : int, aVec : RealVector.vector, bVec : RealVector.vector) : RealVector.vector =
    let
      val mT = symMat (p, aVec)
      val bT = T.fromRealVector ([p], bVec)
      fun tryRidge (damp, tries) =
        if tries > 12 then
          StatsError.fail (StatsError.SingularMatrix, "Hessian matrix is singular")
        else
          let
            val aDamp =
              if Real.== (damp, 0.0) then mT
              else
                let val av = T.toRealVector mT
                in
                  T.fromRealVector ([p, p], RealVector.tabulate (p * p, fn idx =>
                    if idx div p = idx mod p then RealVector.sub (av, idx) + damp
                    else RealVector.sub (av, idx)))
                end
          in
            let
              val chol = L.cholesky {uplo = L.Lower} aDamp
              val sol = L.choleskySolve {uplo = L.Lower} (chol, bT)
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

  fun matMulVec (r : int, k : int, c : int, a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
    let
      val aT = T.fromRealVector ([r, k], a)
      val bT = T.fromRealVector ([k, c], b)
    in
      T.toRealVector (B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0,
                              a = aT, b = bT, beta = 0.0, c = NONE})
    end

  fun matMulAtB (k : int, r : int, c : int, a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
    let
      val aT = T.fromRealVector ([k, r], a)
      val bT = T.fromRealVector ([k, c], b)
    in
      T.toRealVector (B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0,
                              a = aT, b = bT, beta = 0.0, c = NONE})
    end

  fun matMulABt (r : int, k : int, c : int, a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
    let
      val aT = T.fromRealVector ([r, k], a)
      val bT = T.fromRealVector ([c, k], b)
    in
      T.toRealVector (B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0,
                              a = aT, b = bT, beta = 0.0, c = NONE})
    end

  fun dotRV (a : RealVector.vector, b : RealVector.vector) : real =
    let
      val n = RealVector.length a
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + RealVector.sub (a, i) * RealVector.sub (b, i))
    in
      loop (0, 0.0)
    end

  fun normInfRV (v : RealVector.vector) : real =
    RealVector.foldl (fn (x, mx) => Real.max (mx, Real.abs x)) 0.0 v

  (* ---- Key Tuple Sorting & Mapping for Random Terms ---- *)

  fun cmpKeyTuple (a : Int64.int vector, b : Int64.int vector) : order =
    let
      val d = Vector.length a
      fun loop i =
        if i >= d then EQUAL
        else
          let val va = Vector.sub (a, i) val vb = Vector.sub (b, i)
          in
            if Int64.< (va, vb) then LESS
            else if Int64.> (va, vb) then GREATER
            else loop (i + 1)
          end
    in
      loop 0
    end

  fun buildGroupMapping (n : int, gVecs : Int64.int vector list)
    : int * int vector * Int64.int vector * Int64.int vector vector =
    let
      val d = List.length gVecs
      val gArr = Vector.fromList gVecs
      val rowKeys = Vector.tabulate (n, fn i =>
        Vector.tabulate (d, fn k => Vector.sub (Vector.sub (gArr, k), i)))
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
                  case cmpKeyTuple (Vector.sub (rowKeys, oi), Vector.sub (rowKeys, oj)) of
                    GREATER => (Array.update (tmp, k, oj); merge (i, j + 1, k + 1))
                  | _ => (Array.update (tmp, k, oi); merge (i + 1, j, k + 1))
                end
            val () = merge (lo, mid, 0)
            fun cp k =
              if k >= hi - lo then ()
              else (Array.update (order, lo + k, Array.sub (tmp, k)); cp (k + 1))
          in cp 0 end
      val () = sortSlice (0, n)
      val grpIdx = Array.array (n, 0)
      val keysRev = ref ([] : Int64.int vector list)
      fun assign (pos, curGrp, prevKey) =
        if pos >= n then curGrp + 1
        else
          let
            val row = Array.sub (order, pos)
            val key = Vector.sub (rowKeys, row)
            val (nextGrp, pKey) =
              if pos = 0 then (keysRev := [key]; (0, key))
              else if cmpKeyTuple (key, prevKey) = EQUAL then (curGrp, prevKey)
              else (keysRev := key :: (!keysRev); (curGrp + 1, key))
          in
            Array.update (grpIdx, row, nextGrp);
            assign (pos + 1, nextGrp, pKey)
          end
      val gk = assign (0, 0, Vector.fromList [])
      val () =
        if gk > #maxGroups lim then
          StatsError.fail (StatsError.LimitExceeded, "number of groups exceeds maxGroups limit")
        else ()
      val keyTuples = Vector.fromList (List.rev (!keysRev))
      val labels =
        if d = 1 then Vector.tabulate (gk, fn m => Vector.sub (Vector.sub (keyTuples, m), 0))
        else Vector.tabulate (gk, fn m => Int64.fromInt m)
    in
      (gk, Array.vector grpIdx, labels, keyTuples)
    end

  fun lookupKeyTuple (keyTuples : Int64.int vector vector, key : Int64.int vector) : int option =
    let
      val gk = Vector.length keyTuples
      fun bsearch (lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val midKey = Vector.sub (keyTuples, mid)
          in
            case cmpKeyTuple (key, midKey) of
              EQUAL => SOME mid
            | LESS => bsearch (lo, mid - 1)
            | GREATER => bsearch (mid + 1, hi)
          end
    in
      bsearch (0, gk - 1)
    end

  (* ---- Covariance Parameterization Helpers ---- *)

  fun thetaLenFor (cs : cov_struct, qk : int) : int =
    case cs of
      CovUnstructured => (qk * (qk + 1)) div 2
    | CovDiag => qk
    | CovCompoundSym => if qk <= 1 then 1 else 2
    | CovAr1 => if qk <= 1 then 1 else 2

  fun thetaBoundsFor (cs : cov_struct, qk : int) : (real * real * real) list =
    case cs of
      CovUnstructured =>
        let
          fun colLoop (j, acc) =
            if j >= qk then List.rev acc
            else
              let
                fun rowLoop (i, a) =
                  if i >= qk then a
                  else if i = j then rowLoop (i + 1, (1.0, 0.0, Real.posInf) :: a)
                  else rowLoop (i + 1, (0.0, Real.negInf, Real.posInf) :: a)
              in
                colLoop (j + 1, rowLoop (j, acc))
              end
        in
          colLoop (0, [])
        end
    | CovDiag =>
        List.tabulate (qk, fn _ => (1.0, 0.0, Real.posInf))
    | CovCompoundSym =>
        if qk <= 1 then [(1.0, 0.0, Real.posInf)]
        else [(1.0, 0.0, Real.posInf),
              (0.0, ~1.0 / Real.fromInt (qk - 1) + 1.0e~5, 1.0 - 1.0e~5)]
    | CovAr1 =>
        if qk <= 1 then [(1.0, 0.0, Real.posInf)]
        else [(1.0, 0.0, Real.posInf),
              (0.0, ~1.0 + 1.0e~5, 1.0 - 1.0e~5)]

  (* Build qk x qk row-major lower-triangular factor T_k from theta[thetaOff .. thetaOff + thetaLen - 1] *)
  fun buildTBlock (cs : cov_struct, qk : int, theta : RealVector.vector, thetaOff : int) : RealVector.vector =
    let
      val arr = RealArray.array (qk * qk, 0.0)
      val () =
        case cs of
          CovUnstructured =>
            let
              fun colLoop (j, idx) =
                if j >= qk then ()
                else
                  let
                    fun rowLoop (i, p) =
                      if i >= qk then p
                      else (RealArray.update (arr, i * qk + j, RealVector.sub (theta, p)); rowLoop (i + 1, p + 1))
                  in
                    colLoop (j + 1, rowLoop (j, idx))
                  end
            in
              colLoop (0, thetaOff)
            end
        | CovDiag =>
            let
              fun loop j =
                if j >= qk then ()
                else (RealArray.update (arr, j * qk + j, RealVector.sub (theta, thetaOff + j)); loop (j + 1))
            in
              loop 0
            end
        | CovCompoundSym =>
            let
              val tau = RealVector.sub (theta, thetaOff)
            in
              if qk = 1 then
                RealArray.update (arr, 0, tau)
              else
                let
                  val rho = clamp (~1.0 / Real.fromInt (qk - 1) + 1.0e~7, 1.0 - 1.0e~7,
                                   RealVector.sub (theta, thetaOff + 1))
                  fun colLoop (j, sumSq) =
                    if j >= qk then ()
                    else
                      let
                        val diagVal = Real.max (0.0, 1.0 - sumSq)
                        val ljj = Math.sqrt diagVal
                        val cj = if ljj <= 1.0e~15 then 0.0 else (rho - sumSq) / ljj
                        val () = RealArray.update (arr, j * qk + j, tau * ljj)
                        fun fillRows i =
                          if i >= qk then ()
                          else (RealArray.update (arr, i * qk + j, tau * cj); fillRows (i + 1))
                      in
                        fillRows (j + 1);
                        colLoop (j + 1, sumSq + cj * cj)
                      end
                in
                  colLoop (0, 0.0)
                end
            end
        | CovAr1 =>
            let
              val tau = RealVector.sub (theta, thetaOff)
            in
              if qk = 1 then
                RealArray.update (arr, 0, tau)
              else
                let
                  val rho = clamp (~1.0 + 1.0e~7, 1.0 - 1.0e~7,
                                   RealVector.sub (theta, thetaOff + 1))
                  val s = Math.sqrt (Real.max (0.0, 1.0 - rho * rho))
                  fun powRho k =
                    let fun lp (m, acc) = if m <= 0 then acc else lp (m - 1, acc * rho)
                    in lp (k, 1.0) end
                  fun col0 i =
                    if i >= qk then ()
                    else (RealArray.update (arr, i * qk, tau * powRho i); col0 (i + 1))
                  val () = col0 0
                  fun colJ j =
                    if j >= qk then ()
                    else
                      let
                        fun rowI i =
                          if i >= qk then ()
                          else (RealArray.update (arr, i * qk + j, tau * s * powRho (i - j)); rowI (i + 1))
                      in
                        rowI j; colJ (j + 1)
                      end
                in
                  colJ 1
                end
            end
    in
      RealArray.vector arr
    end

  fun buildGBlock (cs : cov_struct, qk : int, theta : RealVector.vector, thetaOff : int) : RealVector.vector =
    let val tMat = buildTBlock (cs, qk, theta, thetaOff)
    in matMulABt (qk, qk, qk, tMat, tMat) end

  (* Analytical dT for CovUnstructured and CovDiag *)
  fun buildDTLinear (cs : cov_struct, qk : int, localIdx : int) : RealVector.vector =
    let
      val arr = RealArray.array (qk * qk, 0.0)
      val () =
        case cs of
          CovDiag => RealArray.update (arr, localIdx * qk + localIdx, 1.0)
        | CovUnstructured =>
            let
              fun find (j, rem) =
                let val len = qk - j
                in
                  if rem < len then RealArray.update (arr, (j + rem) * qk + j, 1.0)
                  else find (j + 1, rem - len)
                end
            in
              find (0, localIdx)
            end
        | _ => ()
    in
      RealArray.vector arr
    end

  (* ---- Expand Random Specifications ---- *)

  fun expandRandomSpecs (n : int, specs : random_spec list)
    : flat_term vector * int * int * RealVector.vector * RealVector.vector * RealVector.vector =
    let
      val () =
        if List.null specs then
          StatsError.fail (StatsError.InvalidConfig, "at least one random-effects term is required")
        else ()

      fun flattenSpec (sp : random_spec, acc : random_spec list) : random_spec list =
        case sp of
          Crossed inner =>
            if List.null inner then
              StatsError.fail (StatsError.InvalidConfig, "Crossed random_spec list cannot be empty")
            else List.foldl flattenSpec acc inner
        | _ => sp :: acc

      val flatSpecs = List.rev (List.foldl flattenSpec [] specs)

      fun checkZOpt (zOpt : T.f64 option, slopeOpt : string vector option) : int * RealVector.vector * string vector =
        case zOpt of
          NONE =>
            let
              val zVec = RealVector.tabulate (n, fn _ => 1.0)
              val names =
                case slopeOpt of
                  NONE => Vector.fromList ["(Intercept)"]
                | SOME sn =>
                    if Vector.length sn <> 1 then
                      StatsError.fail (StatsError.ShapeMismatch, "slopeNames length must match z columns (1)")
                    else sn
            in
              (1, zVec, names)
            end
        | SOME zTen =>
            let
              val (nz, qk) =
                case T.shape zTen of
                  [r, c] => (r, c)
                | _ => StatsError.fail (StatsError.ShapeMismatch, "random z matrix must be 2-D [n, q]")
              val () =
                if nz <> n then
                  StatsError.fail (StatsError.ShapeMismatch, "random z row count must match n")
                else if qk <= 0 then
                  StatsError.fail (StatsError.EmptyData, "random z must have at least 1 column")
                else if qk > #maxFeatures lim then
                  StatsError.fail (StatsError.LimitExceeded, "random z columns exceed maxFeatures limit")
                else ()
              val zv = T.toRealVector zTen
              val () = checkFiniteVec ("random z", zv)
              val names =
                case slopeOpt of
                  NONE =>
                    if qk = 1 then Vector.fromList ["(Intercept)"]
                    else Vector.tabulate (qk, fn j => "z" ^ Int.toString j)
                | SOME sn =>
                    if Vector.length sn <> qk then
                      StatsError.fail (StatsError.ShapeMismatch, "slopeNames length must match z columns")
                    else sn
            in
              (qk, zv, names)
            end

      fun buildOne (tName : string, gVecs : Int64.int vector list, qk : int, zv : RealVector.vector,
                    cs : cov_struct, cNames : string vector,
                    colOff : int, thOff : int,
                    accTerms : flat_term list, accBounds : (real * real * real) list) =
        let
          val (gk, grpIdx, labels, keys) = buildGroupMapping (n, gVecs)
          val thLen = thetaLenFor (cs, qk)
          val bnds = thetaBoundsFor (cs, qk)
          val term : flat_term = {
            termName = tName,
            covStruct = cs,
            qk = qk,
            gk = gk,
            colOff = colOff,
            thetaOff = thOff,
            thetaLen = thLen,
            nKeys = List.length gVecs,
            colNames = cNames,
            groupIdx = grpIdx,
            groupLabels = labels,
            keyTuples = keys,
            zRaw = zv
          }
          val nextCol = colOff + gk * qk
          val () =
            if nextCol > #maxFeatures lim then
              StatsError.fail (StatsError.LimitExceeded, "total random-effect dimension q exceeds limit")
            else ()
        in
          (nextCol, thOff + thLen, term :: accTerms, List.revAppend (bnds, accBounds))
        end

      fun procSpecs ([], colOff, thOff, accTerms, accBounds) =
            (Vector.fromList (List.rev accTerms), colOff, thOff, List.rev accBounds)
        | procSpecs (sp :: rest, colOff, thOff, accTerms, accBounds) =
            case sp of
              RandomIntercept {name, group} =>
                let
                  val gv = checkI64Vec ("group", n, group)
                  val (qk, zv, cNames) = checkZOpt (NONE, NONE)
                  val (nc, nt, ts, bs) = buildOne (name, [gv], qk, zv, CovDiag, cNames, colOff, thOff, accTerms, accBounds)
                in
                  procSpecs (rest, nc, nt, ts, bs)
                end
            | RandomSlope {name, group, z, covStruct, slopeNames} =>
                let
                  val gv = checkI64Vec ("group", n, group)
                  val (qk, zv, cNames) = checkZOpt (SOME z, slopeNames)
                  val (nc, nt, ts, bs) = buildOne (name, [gv], qk, zv, covStruct, cNames, colOff, thOff, accTerms, accBounds)
                in
                  procSpecs (rest, nc, nt, ts, bs)
                end
            | Nested {name, groups, z, covStruct, slopeNames} =>
                let
                  val () =
                    if List.null groups then
                      StatsError.fail (StatsError.InvalidConfig, "Nested random_spec requires at least one group tensor")
                    else ()
                  val gVecs = List.map (fn g => checkI64Vec ("nested group", n, g)) groups
                  val (qk, zv, cNames) = checkZOpt (z, slopeNames)
                  val nLev = List.length gVecs
                  fun loopLev (d, prefix, cO, tO, tAcc, bAcc) =
                    if d >= nLev then (cO, tO, tAcc, bAcc)
                    else
                      let
                        val curPrefix = prefix @ [List.nth (gVecs, d)]
                        val tName =
                          if nLev = 1 then name
                          else name ^ ":L" ^ Int.toString (d + 1)
                        val (nc, nt, ts, bs) = buildOne (tName, curPrefix, qk, zv, covStruct, cNames, cO, tO, tAcc, bAcc)
                      in
                        loopLev (d + 1, curPrefix, nc, nt, ts, bs)
                      end
                  val (nc, nt, ts, bs) = loopLev (0, [], colOff, thOff, accTerms, accBounds)
                in
                  procSpecs (rest, nc, nt, ts, bs)
                end
            | Crossed _ => StatsError.fail (StatsError.InvalidConfig, "unexpected unflattened Crossed")

      val (termsVec, q, nTheta, boundsList) = procSpecs (flatSpecs, 0, 0, [], [])
      val initV = RealVector.fromList (List.map #1 boundsList)
      val loV = RealVector.fromList (List.map #2 boundsList)
      val hiV = RealVector.fromList (List.map #3 boundsList)
    in
      (termsVec, q, nTheta, initV, loV, hiV)
    end

  (* Extract group keys from prediction `randomNew` in the exact same flat order as training *)
  fun extractPredictKeys (nNew : int, specs : random_spec list, terms : flat_term vector)
    : (Int64.int vector vector * RealVector.vector) vector =
    let
      fun flattenSpec (sp : random_spec, acc : random_spec list) : random_spec list =
        case sp of
          Crossed inner =>
            if List.null inner then
              StatsError.fail (StatsError.InvalidConfig, "Crossed random_spec list cannot be empty")
            else List.foldl flattenSpec acc inner
        | _ => sp :: acc

      val flatSpecs = List.rev (List.foldl flattenSpec [] specs)

      fun checkZ (zOpt : T.f64 option, expectedQ : int) : RealVector.vector =
        case zOpt of
          NONE =>
            if expectedQ <> 1 then
              StatsError.fail (StatsError.ShapeMismatch, "randomNew term z column count does not match fitted model")
            else RealVector.tabulate (nNew, fn _ => 1.0)
        | SOME zTen =>
            (case T.shape zTen of
               [r, c] =>
                 if r <> nNew orelse c <> expectedQ then
                   StatsError.fail (StatsError.ShapeMismatch, "randomNew z shape does not match [nNew, q_k]")
                 else
                   let val zv = T.toRealVector zTen
                   in checkFiniteVec ("randomNew z", zv); zv end
             | _ => StatsError.fail (StatsError.ShapeMismatch, "randomNew z must be 2-D"))

      fun expandKeys ([], idx, acc) =
            if idx <> Vector.length terms then
              StatsError.fail (StatsError.ShapeMismatch, "randomNew has fewer random terms than fitted model")
            else Vector.fromList (List.rev acc)
        | expandKeys (sp :: rest, idx, acc) =
            let
              val () =
                if idx >= Vector.length terms then
                  StatsError.fail (StatsError.ShapeMismatch, "randomNew has more random terms than fitted model")
                else ()
            in
              case sp of
                RandomIntercept {group, ...} =>
                  let
                    val term = Vector.sub (terms, idx)
                    val () =
                      if #nKeys term <> 1 then
                        StatsError.fail (StatsError.ShapeMismatch, "randomNew term kind mismatch")
                      else ()
                    val gv = checkI64Vec ("randomNew group", nNew, group)
                    val zv = checkZ (NONE, #qk term)
                    val keys = Vector.tabulate (nNew, fn i => Vector.fromList [Vector.sub (gv, i)])
                  in
                    expandKeys (rest, idx + 1, (keys, zv) :: acc)
                  end
              | RandomSlope {group, z, ...} =>
                  let
                    val term = Vector.sub (terms, idx)
                    val () =
                      if #nKeys term <> 1 then
                        StatsError.fail (StatsError.ShapeMismatch, "randomNew term kind mismatch")
                      else ()
                    val gv = checkI64Vec ("randomNew group", nNew, group)
                    val zv = checkZ (SOME z, #qk term)
                    val keys = Vector.tabulate (nNew, fn i => Vector.fromList [Vector.sub (gv, i)])
                  in
                    expandKeys (rest, idx + 1, (keys, zv) :: acc)
                  end
              | Nested {groups, z, ...} =>
                  let
                    val gVecs = List.map (fn g => checkI64Vec ("randomNew nested group", nNew, g)) groups
                    val nLev = List.length gVecs
                    fun loopLev (d, prefix, curIdx, curAcc) =
                      if d >= nLev then (curIdx, curAcc)
                      else
                        let
                          val () =
                            if curIdx >= Vector.length terms then
                              StatsError.fail (StatsError.ShapeMismatch, "randomNew has more random terms than fitted model")
                            else ()
                          val term = Vector.sub (terms, curIdx)
                          val curPrefix = prefix @ [List.nth (gVecs, d)]
                          val () =
                            if #nKeys term <> List.length curPrefix then
                              StatsError.fail (StatsError.ShapeMismatch, "randomNew nested depth mismatch")
                            else ()
                          val zv = checkZ (z, #qk term)
                          val pArr = Vector.fromList curPrefix
                          val keys = Vector.tabulate (nNew, fn i =>
                            Vector.tabulate (d + 1, fn c => Vector.sub (Vector.sub (pArr, c), i)))
                        in
                          loopLev (d + 1, curPrefix, curIdx + 1, (keys, zv) :: curAcc)
                        end
                    val (nextIdx, nextAcc) = loopLev (0, [], idx, acc)
                  in
                    expandKeys (rest, nextIdx, nextAcc)
                  end
              | Crossed _ => StatsError.fail (StatsError.InvalidConfig, "unexpected unflattened Crossed")
            end
    in
      expandKeys (flatSpecs, 0, [])
    end

  (* ---- Sparse Block-Template & Z^T W Z / Z^T W X Construction ---- *)

  fun sortUniqueInts (xs : int list) : int list =
    let
      val arr = Array.fromList xs
      val len = Array.length arr
      fun sortSlice (lo, hi) =
        if hi - lo <= 1 then ()
        else
          let
            val mid = lo + (hi - lo) div 2
            val () = (sortSlice (lo, mid); sortSlice (mid, hi))
            val tmp = Array.array (hi - lo, 0)
            fun merge (i, j, k) =
              if i >= mid andalso j >= hi then ()
              else if i >= mid then (Array.update (tmp, k, Array.sub (arr, j)); merge (i, j + 1, k + 1))
              else if j >= hi then (Array.update (tmp, k, Array.sub (arr, i)); merge (i + 1, j, k + 1))
              else
                let val vi = Array.sub (arr, i) val vj = Array.sub (arr, j)
                in if vi <= vj then (Array.update (tmp, k, vi); merge (i + 1, j, k + 1))
                   else (Array.update (tmp, k, vj); merge (i, j + 1, k + 1)) end
            val () = merge (lo, mid, 0)
            fun cp k = if k >= hi - lo then () else (Array.update (arr, lo + k, Array.sub (tmp, k)); cp (k + 1))
          in cp 0 end
      val () = sortSlice (0, len)
      fun dedup (i, prev, acc) =
        if i >= len then List.rev acc
        else
          let val v = Array.sub (arr, i)
          in if i = 0 orelse v <> prev then dedup (i + 1, v, v :: acc)
             else dedup (i + 1, prev, acc) end
    in
      dedup (0, 0, [])
    end

  fun buildSparseTemplate (n : int, q : int, terms : flat_term vector, weightsOpt : RealVector.vector option)
    : sparse_template =
    let
      val nTerms = Vector.length terms
      val blkOffArr = Array.array (nTerms + 1, 0)
      fun countBlks (k, acc) =
        if k >= nTerms then acc
        else
          let
            val () = Array.update (blkOffArr, k, acc)
          in
            countBlks (k + 1, acc + #gk (Vector.sub (terms, k)))
          end
      val nBlks = countBlks (0, 0)
      val () = Array.update (blkOffArr, nTerms, nBlks)
      val blkOff = Array.vector blkOffArr

      val blkTerm = Array.array (nBlks, 0)
      val blkGrp = Array.array (nBlks, 0)
      val () =
        let
          fun markK k =
            if k >= nTerms then ()
            else
              let
                val gk = #gk (Vector.sub (terms, k))
                val bo = Vector.sub (blkOff, k)
                fun markM m =
                  if m >= gk then ()
                  else (Array.update (blkTerm, bo + m, k); Array.update (blkGrp, bo + m, m); markM (m + 1))
              in markM 0; markK (k + 1) end
        in markK 0 end

      (* For each block b1, collect all active b2 >= b1 co-occurring in observations *)
      val blkAdjRaw = Array.array (nBlks, [] : int list)
      val rowTerms = Array.array (q, {k = 0, m = 0})
      val () =
        let
          fun markRT k =
            if k >= nTerms then ()
            else
              let
                val t = Vector.sub (terms, k)
                val qk = #qk t
                val gk = #gk t
                val co = #colOff t
                fun lpM m =
                  if m >= gk then ()
                  else
                    let
                      fun lpL l =
                        if l >= qk then ()
                        else (Array.update (rowTerms, co + m * qk + l, {k = k, m = m}); lpL (l + 1))
                    in lpL 0; lpM (m + 1) end
              in lpM 0; markK' (k + 1) end
          and markK' k = markRT k
        in markRT 0 end

      fun scanObs i =
        if i >= n then ()
        else
          let
            fun k1Loop k1 =
              if k1 >= nTerms then ()
              else
                let
                  val t1 = Vector.sub (terms, k1)
                  val m1 = Vector.sub (#groupIdx t1, i)
                  val b1 = Vector.sub (blkOff, k1) + m1
                  val () = Array.update (blkAdjRaw, b1, b1 :: Array.sub (blkAdjRaw, b1))
                  fun k2Loop k2 =
                    if k2 >= nTerms then ()
                    else
                      let
                        val t2 = Vector.sub (terms, k2)
                        val m2 = Vector.sub (#groupIdx t2, i)
                        val b2 = Vector.sub (blkOff, k2) + m2
                        val (lo, hi) = if b1 <= b2 then (b1, b2) else (b2, b1)
                      in
                        Array.update (blkAdjRaw, lo, hi :: Array.sub (blkAdjRaw, lo));
                        k2Loop (k2 + 1)
                      end
                in
                  k2Loop (k1 + 1);
                  k1Loop (k1 + 1)
                end
          in
            k1Loop 0;
            scanObs (i + 1)
          end
      val () = scanObs 0

      val blkAdj = Array.tabulate (nBlks, fn b => sortUniqueInts (Array.sub (blkAdjRaw, b)))

      (* Build symmetric adjacency list for CSR rows 0 .. q - 1 *)
      val rowColsRaw = Array.array (q, [] : int list)
      fun addBlockCols b1 =
        if b1 >= nBlks then ()
        else
          let
            val k1 = Array.sub (blkTerm, b1)
            val m1 = Array.sub (blkGrp, b1)
            val t1 = Vector.sub (terms, k1)
            val q1 = #qk t1
            val rBase = #colOff t1 + m1 * q1
            val nbrs = Array.sub (blkAdj, b1)
            fun lpNbr [] = ()
              | lpNbr (b2 :: bs) =
                  let
                    val k2 = Array.sub (blkTerm, b2)
                    val m2 = Array.sub (blkGrp, b2)
                    val t2 = Vector.sub (terms, k2)
                    val q2 = #qk t2
                    val cBase = #colOff t2 + m2 * q2
                    fun rLp lr =
                      if lr >= q1 then ()
                      else
                        let
                          val r = rBase + lr
                          fun cLp lc =
                            if lc >= q2 then ()
                            else
                              let val c = cBase + lc
                              in
                                Array.update (rowColsRaw, r, c :: Array.sub (rowColsRaw, r));
                                if b1 <> b2 orelse lr <> lc then
                                  Array.update (rowColsRaw, c, r :: Array.sub (rowColsRaw, c))
                                else ();
                                cLp (lc + 1)
                              end
                        in cLp 0; rLp (lr + 1) end
                  in
                    rLp 0;
                    lpNbr bs
                  end
          in
            lpNbr nbrs;
            addBlockCols (b1 + 1)
          end
      val () = addBlockCols 0

      val rowCols = Array.tabulate (q, fn r => Vector.fromList (sortUniqueInts (Array.sub (rowColsRaw, r))))
      val rpArr = Array.array (q + 1, 0)
      fun buildRp (r, acc) =
        if r >= q then Array.update (rpArr, q, acc)
        else
          let val len = Vector.length (Array.sub (rowCols, r))
          in Array.update (rpArr, r, acc); buildRp (r + 1, acc + len) end
      val () = buildRp (0, 0)
      val nnzA = Array.sub (rpArr, q)
      val ciArr = Array.array (nnzA, 0)
      fun fillCi r =
        if r >= q then ()
        else
          let
            val base = Array.sub (rpArr, r)
            val colsR = Array.sub (rowCols, r)
            val len = Vector.length colsR
            fun cp j =
              if j >= len then ()
              else (Array.update (ciArr, base + j, Vector.sub (colsR, j)); cp (j + 1))
          in cp 0; fillCi (r + 1) end
      val () = fillCi 0
      val rowPtr = Array.vector rpArr
      val colIdx = Array.vector ciArr

      fun findSlot (r : int, c : int) : int =
        let
          val lo = Vector.sub (rowPtr, r)
          val hi = Vector.sub (rowPtr, r + 1) - 1
          fun bs (l, h) =
            let val mid = l + (h - l) div 2 val mc = Vector.sub (colIdx, mid)
            in if mc = c then mid else if c < mc then bs (l, mid - 1) else bs (mid + 1, h) end
        in
          bs (lo, hi)
        end

      val diagSlots = Vector.tabulate (q, fn r => findSlot (r, r))

      (* Build list of active pairs with precomputed CSR slots and Z^T W Z matrices *)
      val pairListRev = ref ([] : {
        blk1 : int, blk2 : int, k1 : int, m1 : int, k2 : int, m2 : int,
        zWz : RealArray.array, slots : int vector, symSlots : int vector
      } list)

      (* Map (b1, b2) -> pair index for fast accumulation over observations *)
      val pairLookup = Array.tabulate (nBlks, fn b1 =>
        let
          val nbrs = Array.sub (blkAdj, b1)
          fun mk [] = []
            | mk (b2 :: bs) =
                let
                  val k1 = Array.sub (blkTerm, b1)
                  val m1 = Array.sub (blkGrp, b1)
                  val k2 = Array.sub (blkTerm, b2)
                  val m2 = Array.sub (blkGrp, b2)
                  val t1 = Vector.sub (terms, k1)
                  val t2 = Vector.sub (terms, k2)
                  val q1 = #qk t1
                  val q2 = #qk t2
                  val rBase = #colOff t1 + m1 * q1
                  val cBase = #colOff t2 + m2 * q2
                  val zWzArr = RealArray.array (q1 * q2, 0.0)
                  val slotListRev = ref ([] : int list)
                  val symListRev = ref ([] : int list)
                  val () =
                    if b1 = b2 then
                      let
                        fun rLp lr =
                          if lr >= q1 then ()
                          else
                            let
                              fun cLp lc =
                                if lc >= q1 then ()
                                else
                                  let
                                    val s = findSlot (rBase + lr, cBase + lc)
                                    val ss = if lr = lc then ~1 else findSlot (cBase + lc, rBase + lr)
                                  in
                                    slotListRev := s :: (!slotListRev);
                                    symListRev := ss :: (!symListRev);
                                    cLp (lc + 1)
                                  end
                            in cLp lr; rLp (lr + 1) end
                      in rLp 0 end
                    else
                      let
                        fun rLp lr =
                          if lr >= q1 then ()
                          else
                            let
                              fun cLp lc =
                                if lc >= q2 then ()
                                else
                                  let
                                    val s = findSlot (rBase + lr, cBase + lc)
                                    val ss = findSlot (cBase + lc, rBase + lr)
                                  in
                                    slotListRev := s :: (!slotListRev);
                                    symListRev := ss :: (!symListRev);
                                    cLp (lc + 1)
                                  end
                            in cLp 0; rLp (lr + 1) end
                      in rLp 0 end
                  val recItem = {
                    blk1 = b1, blk2 = b2, k1 = k1, m1 = m1, k2 = k2, m2 = m2,
                    zWz = zWzArr,
                    slots = Vector.fromList (List.rev (!slotListRev)),
                    symSlots = Vector.fromList (List.rev (!symListRev))
                  }
                  val () = pairListRev := recItem :: (!pairListRev)
                in
                  (b2, zWzArr) :: mk bs
                end
        in
          Vector.fromList (mk nbrs)
        end)

      fun findZtzArr (b1 : int, b2 : int) : RealArray.array =
        let
          val vec = Array.sub (pairLookup, b1)
          val len = Vector.length vec
          fun bs (lo, hi) =
            let
              val mid = lo + (hi - lo) div 2
              val (c, arr) = Vector.sub (vec, mid)
            in
              if c = b2 then arr else if b2 < c then bs (lo, mid - 1) else bs (mid + 1, hi)
            end
        in
          bs (0, len - 1)
        end

      (* Accumulate Z^T W Z *)
      fun accumObs i =
        if i >= n then ()
        else
          let
            val wi = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
          in
            if wi <= 0.0 then accumObs (i + 1)
            else
              let
                fun k1Lp k1 =
                  if k1 >= nTerms then ()
                  else
                    let
                      val t1 = Vector.sub (terms, k1)
                      val m1 = Vector.sub (#groupIdx t1, i)
                      val b1 = Vector.sub (blkOff, k1) + m1
                      val q1 = #qk t1
                      val z1 = #zRaw t1
                      val off1 = i * q1
                      fun k2Lp k2 =
                        if k2 >= nTerms then ()
                        else
                          let
                            val t2 = Vector.sub (terms, k2)
                            val m2 = Vector.sub (#groupIdx t2, i)
                            val b2 = Vector.sub (blkOff, k2) + m2
                            val q2 = #qk t2
                            val z2 = #zRaw t2
                            val off2 = i * q2
                            val (arr, swap) =
                              if b1 <= b2 then (findZtzArr (b1, b2), false)
                              else (findZtzArr (b2, b1), true)
                            fun upd (r, c, v) =
                              let val idx = if swap then c * q1 + r else r * q2 + c
                              in RealArray.update (arr, idx, RealArray.sub (arr, idx) + v) end
                            fun lp1 lr =
                              if lr >= q1 then ()
                              else
                                let
                                  val wz1 = wi * RealVector.sub (z1, off1 + lr)
                                  fun lp2 lc =
                                    if lc >= q2 then ()
                                    else (upd (lr, lc, wz1 * RealVector.sub (z2, off2 + lc)); lp2 (lc + 1))
                                in lp2 0; lp1 (lr + 1) end
                          in
                            lp1 0;
                            k2Lp (k2 + 1)
                          end
                    in
                      k2Lp k1;
                      k1Lp (k1 + 1)
                    end
              in
                k1Lp 0;
                accumObs (i + 1)
              end
          end
      val () = accumObs 0

      val activePairs = Vector.fromList (List.rev (List.map (fn p => {
        blk1 = #blk1 p, blk2 = #blk2 p, k1 = #k1 p, m1 = #m1 p, k2 = #k2 p, m2 = #m2 p,
        zWz = RealArray.vector (#zWz p),
        slots = #slots p,
        symSlots = #symSlots p
      }) (!pairListRev)))
      val symPat = S.fromCsrReal {
        rows = q,
        cols = q,
        rowPtr = rowPtr,
        colIdx = colIdx,
        values = RealVector.tabulate (nnzA, fn _ => 1.0)
      }
      val symbolic = S.analyzeSparseSpd symPat
    in
      {
        q = q,
        nTerms = nTerms,
        nBlks = nBlks,
        blkOff = blkOff,
        rowPtr = rowPtr,
        colIdx = colIdx,
        nnzA = nnzA,
        diagSlots = diagSlots,
        symbolic = symbolic,
        activePairs = activePairs,
        rowTerms = rowTerms
      }
    end

  (* Build symmetric CSR matrix `A(theta) = Lambda^T (Z^T W Z) Lambda + I_q` or custom block-values *)
  fun buildSparseAFromWeights (tmpl : sparse_template, terms : flat_term vector,
                               theta : RealVector.vector,
                               customBlocksOpt : RealVector.vector vector option) : S.csr_mat =
    let
      val q = #q tmpl
      val nTerms = #nTerms tmpl
      val tMats = Vector.tabulate (nTerms, fn k =>
        let val term = Vector.sub (terms, k)
        in buildTBlock (#covStruct term, #qk term, theta, #thetaOff term) end)
      val outVals = RealArray.array (#nnzA tmpl, 0.0)
      val pairs = #activePairs tmpl
      val nPairs = Vector.length pairs

      fun procPair idx =
        if idx >= nPairs then ()
        else
          let
            val pair = Vector.sub (pairs, idx)
            val b1 = #blk1 pair
            val b2 = #blk2 pair
            val k1 = #k1 pair
            val k2 = #k2 pair
            val q1 = #qk (Vector.sub (terms, k1))
            val q2 = #qk (Vector.sub (terms, k2))
            val t1 = Vector.sub (tMats, k1)
            val t2 = Vector.sub (tMats, k2)
            val blockMat =
              case customBlocksOpt of
                NONE => #zWz pair
              | SOME cb => Vector.sub (cb, idx)
            (* Compute T1^T * blockMat * T2 *)
            val t1M = matMulAtB (q1, q1, q2, t1, blockMat)
            val prod = matMulVec (q1, q2, q2, t1M, t2)
            val slots = #slots pair
            val symSlots = #symSlots pair
          in
            if b1 = b2 then
              let
                fun lp (lr, lc, sIdx) =
                  if lr >= q1 then ()
                  else if lc >= q1 then lp (lr + 1, lr + 1, sIdx)
                  else
                    let
                      val v = if lr = lc then RealVector.sub (prod, lr * q1 + lc)
                              else 0.5 * (RealVector.sub (prod, lr * q1 + lc) + RealVector.sub (prod, lc * q1 + lr))
                      val s = Vector.sub (slots, sIdx)
                      val ss = Vector.sub (symSlots, sIdx)
                    in
                      RealArray.update (outVals, s, v);
                      if ss >= 0 then RealArray.update (outVals, ss, v) else ();
                      lp (lr, lc + 1, sIdx + 1)
                    end
              in
                lp (0, 0, 0)
              end
            else
              let
                fun lp (lr, lc, sIdx) =
                  if lr >= q1 then ()
                  else if lc >= q2 then lp (lr + 1, 0, sIdx)
                  else
                    let
                      val v = RealVector.sub (prod, lr * q2 + lc)
                      val s = Vector.sub (slots, sIdx)
                      val ss = Vector.sub (symSlots, sIdx)
                    in
                      RealArray.update (outVals, s, v);
                      RealArray.update (outVals, ss, v);
                      lp (lr, lc + 1, sIdx + 1)
                    end
              in
                lp (0, 0, 0)
              end;
            procPair (idx + 1)
          end
      val () = procPair 0

      (* Add +I_q on the diagonal *)
      val diagSlots = #diagSlots tmpl
      fun addDiag r =
        if r >= q then ()
        else
          let val ds = Vector.sub (diagSlots, r)
          in RealArray.update (outVals, ds, RealArray.sub (outVals, ds) + 1.0); addDiag (r + 1) end
      val () = addDiag 0
    in
      S.fromCsrReal {
        rows = q,
        cols = q,
        rowPtr = #rowPtr tmpl,
        colIdx = #colIdx tmpl,
        values = RealArray.vector outVals
      }
    end

  (* Apply Lambda_theta (or Lambda_theta^T) to a `[q, kCols]` matrix stored row-major *)
  fun applyLambdaMat (trans : bool, terms : flat_term vector, theta : RealVector.vector,
                      q : int, kCols : int, mat : RealVector.vector) : RealVector.vector =
    let
      val nTerms = Vector.length terms
      val out = RealArray.array (q * kCols, 0.0)
      fun procTerm k =
        if k >= nTerms then ()
        else
          let
            val term = Vector.sub (terms, k)
            val qk = #qk term
            val gk = #gk term
            val co = #colOff term
            val tMat = buildTBlock (#covStruct term, qk, theta, #thetaOff term)
            fun procGroup m =
              if m >= gk then ()
              else
                let
                  val rowBase = co + m * qk
                  fun rLoop r =
                    if r >= qk then ()
                    else
                      let
                        fun cLoop c =
                          if c >= kCols then ()
                          else
                            let
                              fun sumL (l, acc) =
                                if l >= qk then acc
                                else
                                  let val tVal = if trans then RealVector.sub (tMat, l * qk + r)
                                                 else RealVector.sub (tMat, r * qk + l)
                                  in sumL (l + 1, acc + tVal * RealVector.sub (mat, (rowBase + l) * kCols + c)) end
                            in
                              RealArray.update (out, (rowBase + r) * kCols + c, sumL (0, 0.0));
                              cLoop (c + 1)
                            end
                      in cLoop 0; rLoop (r + 1) end
                in
                  rLoop 0; procGroup (m + 1)
                end
          in
            procGroup 0; procTerm (k + 1)
          end
      val () = procTerm 0
    in
      RealArray.vector out
    end

  (* Compute Z * b (n-vector) from b in R^q *)
  fun mulZb (n : int, terms : flat_term vector, bVec : RealVector.vector) : RealVector.vector =
    let
      val nTerms = Vector.length terms
      val out = RealArray.array (n, 0.0)
      fun procObs i =
        if i >= n then ()
        else
          let
            fun sumK (k, acc) =
              if k >= nTerms then acc
              else
                let
                  val term = Vector.sub (terms, k)
                  val qk = #qk term
                  val m = Vector.sub (#groupIdx term, i)
                  val bOff = #colOff term + m * qk
                  val zOff = i * qk
                  val zv = #zRaw term
                  fun sumL (l, a) =
                    if l >= qk then a
                    else sumL (l + 1, a + RealVector.sub (zv, zOff + l) * RealVector.sub (bVec, bOff + l))
                in
                  sumK (k + 1, sumL (0, acc))
                end
          in
            RealArray.update (out, i, sumK (0, 0.0));
            procObs (i + 1)
          end
      val () = procObs 0
    in
      RealArray.vector out
    end

  (* Compute Z^T * v (q-vector) from v in R^n *)
  fun mulZtV (n : int, q : int, terms : flat_term vector, v : RealVector.vector) : RealVector.vector =
    let
      val nTerms = Vector.length terms
      val out = RealArray.array (q, 0.0)
      fun procObs i =
        if i >= n then ()
        else
          let
            val vi = RealVector.sub (v, i)
            fun lpK k =
              if k >= nTerms then ()
              else
                let
                  val term = Vector.sub (terms, k)
                  val qk = #qk term
                  val m = Vector.sub (#groupIdx term, i)
                  val bOff = #colOff term + m * qk
                  val zOff = i * qk
                  val zv = #zRaw term
                  fun lpL l =
                    if l >= qk then ()
                    else
                      (RealArray.update (out, bOff + l,
                         RealArray.sub (out, bOff + l) + vi * RealVector.sub (zv, zOff + l));
                       lpL (l + 1))
                in lpL 0; lpK (k + 1) end
          in lpK 0; procObs (i + 1) end
      val () = procObs 0
    in
      RealArray.vector out
    end

  (* ---- Bounded Numerical Gradient & Optimization Wrappers ---- *)

  fun gradCentralBounded (f : RealVector.vector -> real, x : RealVector.vector,
                          lo : RealVector.vector, hi : RealVector.vector,
                          stepScale : real) : RealVector.vector =
    let
      val d = RealVector.length x
      val arr = RealArray.array (d, 0.0)
      val xArr = RealArray.tabulate (d, fn i => RealVector.sub (x, i))
      fun evalAt () = f (RealArray.vector xArr)
      fun loop j =
        if j >= d then ()
        else
          let
            val xj = RealVector.sub (x, j)
            val lj = RealVector.sub (lo, j)
            val hj = RealVector.sub (hi, j)
            val h = stepScale * Real.max (1.0, Real.abs xj)
            val canMinus = xj - h >= lj
            val canPlus = xj + h <= hj
            val g =
              if canMinus andalso canPlus then
                let
                  val () = RealArray.update (xArr, j, xj + h)
                  val fp = evalAt ()
                  val () = RealArray.update (xArr, j, xj - h)
                  val fm = evalAt ()
                  val () = RealArray.update (xArr, j, xj)
                in
                  (fp - fm) / (2.0 * h)
                end
              else if canPlus then
                let
                  val f0 = evalAt ()
                  val () = RealArray.update (xArr, j, xj + h)
                  val f1 = evalAt ()
                  val g1 =
                    if xj + 2.0 * h <= hj then
                      let
                        val () = RealArray.update (xArr, j, xj + 2.0 * h)
                        val f2 = evalAt ()
                      in (~3.0 * f0 + 4.0 * f1 - f2) / (2.0 * h) end
                    else (f1 - f0) / h
                  val () = RealArray.update (xArr, j, xj)
                in g1 end
              else if canMinus then
                let
                  val f0 = evalAt ()
                  val () = RealArray.update (xArr, j, xj - h)
                  val f1 = evalAt ()
                  val g1 =
                    if xj - 2.0 * h >= lj then
                      let
                        val () = RealArray.update (xArr, j, xj - 2.0 * h)
                        val f2 = evalAt ()
                      in (3.0 * f0 - 4.0 * f1 + f2) / (2.0 * h) end
                    else (f0 - f1) / h
                  val () = RealArray.update (xArr, j, xj)
                in g1 end
              else 0.0
          in
            RealArray.update (arr, j, g);
            loop (j + 1)
          end
      val () = loop 0
    in
      RealArray.vector arr
    end

  fun grad4ptBounded (f : RealVector.vector -> real, x : RealVector.vector,
                      lo : RealVector.vector, hi : RealVector.vector) : RealVector.vector =
    let
      val d = RealVector.length x
      val arr = RealArray.array (d, 0.0)
      val xArr = RealArray.tabulate (d, fn i => RealVector.sub (x, i))
      fun evalAt () = f (RealArray.vector xArr)
      fun loop j =
        if j >= d then ()
        else
          let
            val xj = RealVector.sub (x, j)
            val lj = RealVector.sub (lo, j)
            val hj = RealVector.sub (hi, j)
            val h = 1.0e~4 * Real.max (1.0, Real.abs xj)
            val g =
              if xj - 2.0 * h >= lj andalso xj + 2.0 * h <= hj then
                let
                  val () = RealArray.update (xArr, j, xj + 2.0 * h)
                  val fp2 = evalAt ()
                  val () = RealArray.update (xArr, j, xj + h)
                  val fp1 = evalAt ()
                  val () = RealArray.update (xArr, j, xj - h)
                  val fm1 = evalAt ()
                  val () = RealArray.update (xArr, j, xj - 2.0 * h)
                  val fm2 = evalAt ()
                  val () = RealArray.update (xArr, j, xj)
                in
                  (~fp2 + 8.0 * fp1 - 8.0 * fm1 + fm2) / (12.0 * h)
                end
              else
                RealVector.sub (gradCentralBounded (f, x, lo, hi, 1.0e~5), j)
          in
            RealArray.update (arr, j, g);
            loop (j + 1)
          end
      val () = loop 0
    in
      RealArray.vector arr
    end

  fun runBoxedOptimization {
    objective : RealVector.vector -> real,
    initial : RealVector.vector,
    lower : RealVector.vector,
    upper : RealVector.vector,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } : {params : RealVector.vector, objective : real, iterations : int, gradNorm : real} =
    let
      val d = RealVector.length initial
      val bestParams = ref initial
      val bestObj = ref (objective initial)
      val evalObj = fn v =>
        let val y = objective v
        in
          if Real.isFinite y andalso y < !bestObj then (bestObj := y; bestParams := v) else ();
          y
        end
      val loOpt = Vector.tabulate (d, fn j =>
        let val x = RealVector.sub (lower, j)
        in if Real.== (x, Real.negInf) then NONE else SOME x end)
      val hiOpt = Vector.tabulate (d, fn j =>
        let val x = RealVector.sub (upper, j)
        in if Real.== (x, Real.posInf) then NONE else SOME x end)

      fun runLbfgs (start : RealVector.vector, stepScale : real, gTol : real, sTol : real, mIt : int) : int =
        let
          val res = TensorOptimize.lbfgsB {
            objective = fn t => evalObj (T.toRealVector t),
            grad = fn t => T.fromRealVector ([d], gradCentralBounded (objective, T.toRealVector t, lower, upper, stepScale)),
            initial = T.fromRealVector ([d], start),
            lower = loOpt,
            upper = hiOpt,
            historySize = 10,
            gradTol = gTol,
            stepTol = sTol,
            maxIter = mIt
          }
          val pV = T.toRealVector (#params res)
          val oV = #objective res
        in
          if Real.isFinite oV andalso oV < !bestObj then (bestObj := oV; bestParams := pV) else ();
          #iterations res
        end
        handle MathError.Error _ => 0
             | TensorError.TensorError _ => 0

      val it1 = runLbfgs (initial, 1.0e~5, gradTol, stepTol, Int.max (maxIter, 400))

      (* Nelder-Mead polish respecting box bounds *)
      fun inBounds v =
        let
          fun lp j =
            if j >= d then true
            else
              let val xj = Vector.sub (v, j)
              in if xj < RealVector.sub (lower, j) orelse xj > RealVector.sub (upper, j) then false
                 else lp (j + 1) end
        in lp 0 end
      fun toBoxed rv = Vector.tabulate (d, fn j => RealVector.sub (rv, j))
      fun fromBoxed v = RealVector.tabulate (d, fn j => Vector.sub (v, j))
      val stepBoxed = Vector.tabulate (d, fn j =>
        let
          val xj = RealVector.sub (!bestParams, j)
          val s = 0.05 * Real.max (0.1, Real.abs xj)
          val hiRoom = RealVector.sub (upper, j) - xj
          val loRoom = xj - RealVector.sub (lower, j)
        in
          if hiRoom >= s then s else if loRoom >= s then ~s else 0.5 * Real.max (hiRoom, 1.0e~4)
        end)
      val it2 =
        let
          val nmRes = Optimize.nelderMead {
            objective = fn v =>
              if not (inBounds v) then 1.0e30
              else evalObj (fromBoxed v),
            initial = toBoxed (!bestParams),
            step = stepBoxed,
            tol = 1.0e~12,
            maxIter = Int.max (maxIter, 600)
          }
          val pV = fromBoxed (#params nmRes)
          val oV = #objective nmRes
        in
          if inBounds (#params nmRes) andalso Real.isFinite oV andalso oV < !bestObj then
            (bestObj := oV; bestParams := pV)
          else ();
          #iterations nmRes
        end
        handle MathError.Error _ => 0

      (* Tight L-BFGS-B polish after Nelder-Mead *)
      val it3 = runLbfgs (!bestParams, 1.0e~5, Real.min (gradTol, 1.0e~10), 1.0e~14, 150)

      val g4 = grad4ptBounded (objective, !bestParams, lower, upper)
      val gNorm = normInfRV g4
    in
      {params = !bestParams, objective = !bestObj, iterations = it1 + it2 + it3, gradNorm = gNorm}
    end

  (* ---- LMER Core: Profiled Sparse-Cholesky REML / ML ---- *)

  type lmer_eval = {
    deviance : real,
    sigma : real,
    r2 : real,
    logDetA : real,
    logDetCxx : real,
    beta : RealVector.vector,
    uMode : RealVector.vector,
    bMode : RealVector.vector,
    cxx : RealVector.vector,
    mxMat : RealVector.vector,
    fac : S.spd_factor
  }

  fun evalLmerCore (reml : bool, n : int, p : int, q : int,
                    x : RealVector.vector, yAdj : RealVector.vector,
                    weightsOpt : RealVector.vector option, sumLogW : real,
                    terms : flat_term vector, tmpl : sparse_template,
                    ztWx : RealVector.vector, ztWy : RealVector.vector,
                    xtWx : RealVector.vector, xtWy : RealVector.vector, ytWy : real,
                    theta : RealVector.vector) : lmer_eval =
    let
      val aCsr = buildSparseAFromWeights (tmpl, terms, theta, NONE)
      val fac = S.factorizeSparseSpd (#symbolic tmpl, aCsr)
      val logDetA = S.logDetFactor fac
      val bx = applyLambdaMat (true, terms, theta, q, p, ztWx)
      val by = applyLambdaMat (true, terms, theta, q, 1, ztWy)
      val bxT = T.fromRealVector ([q, p], bx)
      val mxT = S.solveFactorMat (fac, bxT)
      val mxMat = T.toRealVector mxT
      val myVec = S.solveFactor (fac, Vector.tabulate (q, fn i => RealVector.sub (by, i)))
      val my = RealVector.tabulate (q, fn i => Vector.sub (myVec, i))

      val bxtMx = matMulAtB (q, p, p, bx, mxMat)
      val cxx = RealVector.tabulate (p * p, fn idx =>
        let
          val i = idx div p val j = idx mod p
          val idxT = j * p + i
        in
          0.5 * ((RealVector.sub (xtWx, idx) - RealVector.sub (bxtMx, idx))
               + (RealVector.sub (xtWx, idxT) - RealVector.sub (bxtMx, idxT)))
        end)
      val bxtMy = matMulAtB (q, p, 1, bx, my)
      val cxy = RealVector.tabulate (p, fn j => RealVector.sub (xtWy, j) - RealVector.sub (bxtMy, j))

      val cxxT = T.fromRealVector ([p, p], cxx)
      val cholCxx = L.cholesky {uplo = L.Lower} cxxT
      val logDetCxx =
        let
          val lv = T.toRealVector cholCxx
          fun lp (j, acc) =
            if j >= p then 2.0 * acc
            else lp (j + 1, acc + Math.ln (RealVector.sub (lv, j * p + j)))
        in lp (0, 0.0) end
      val betaT = L.choleskySolve {uplo = L.Lower} (cholCxx, T.fromRealVector ([p], cxy))
      val beta = T.toRealVector betaT

      (* u_mode = my - M_X * beta; b_mode = Lambda * u_mode *)
      val mxBeta = matMulVec (q, p, 1, mxMat, beta)
      val uMode = RealVector.tabulate (q, fn i => RealVector.sub (my, i) - RealVector.sub (mxBeta, i))
      val bMode = applyLambdaMat (false, terms, theta, q, 1, uMode)

      (* Zero-cancellation penalized RSS: ||W^{1/2}(yAdj - X beta - Z b)||^2 + ||u||^2 *)
      val xBeta = matMulVec (n, p, 1, x, beta)
      val zB = mulZb (n, terms, bMode)
      val rssObs =
        let
          fun lp (i, acc) =
            if i >= n then acc
            else
              let
                val ri = RealVector.sub (yAdj, i) - RealVector.sub (xBeta, i) - RealVector.sub (zB, i)
                val wi = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
              in lp (i + 1, acc + wi * ri * ri) end
        in lp (0, 0.0) end
      val uuNorm = dotRV (uMode, uMode)
      val r2 = Real.max (1.0e~300, rssObs + uuNorm)
      val denom = if reml then Real.fromInt (n - p) else Real.fromInt n
      val sigma2 = r2 / denom
      val dev =
        (if reml then logDetA + logDetCxx else logDetA)
        - sumLogW
        + denom * (1.0 + ln2Pi + Math.ln sigma2)
    in
      {
        deviance = dev,
        sigma = Math.sqrt sigma2,
        r2 = r2,
        logDetA = logDetA,
        logDetCxx = logDetCxx,
        beta = beta,
        uMode = uMode,
        bMode = bMode,
        cxx = cxx,
        mxMat = mxMat,
        fac = fac
      }
    end

  fun fitLmerInternal {reml, x, y, random, weights, offset, featureNames, maxIter, tol, alpha} : lmer_fit =
    let
      val (n, p, xv, yv, fNames) = checkDesignAndY (x, y, featureNames)
      val () = checkAlpha ("alpha", alpha)
      val () = checkTolMaxIter (tol, maxIter)
      val wOpt = checkOptVec ("weights", n, weights)
      val oOpt = checkOptVec ("offset", n, offset)
      val () =
        case wOpt of
          NONE => ()
        | SOME wv =>
            let
              fun chk i =
                if i >= n then ()
                else if RealVector.sub (wv, i) <= 0.0 then
                  StatsError.fail (StatsError.InvalidInput, "weights in fitLmer must be strictly positive")
                else chk (i + 1)
            in chk 0 end
      val () =
        if reml andalso n <= p then
          StatsError.fail (StatsError.InsufficientData, "REML requires n > p")
        else if n < p then
          StatsError.fail (StatsError.InsufficientData, "fitLmer requires n >= p")
        else ()
      val sumLogW =
        case wOpt of
          NONE => 0.0
        | SOME wv => RealVector.foldl (fn (w, acc) => acc + Math.ln w) 0.0 wv

      (* Verify X has full column rank p *)
      val sqrtW =
        case wOpt of
          NONE => RealVector.tabulate (n, fn _ => 1.0)
        | SOME wv => RealVector.map Math.sqrt wv
      val xW = T.fromRealVector ([n, p], RealVector.tabulate (n * p, fn idx =>
        RealVector.sub (sqrtW, idx div p) * RealVector.sub (xv, idx)))
      val {r = rMat, ...} = L.qrPivoted {mode = L.QrReduced} xW
      val rV = T.toRealVector rMat
      val r00 = Real.abs (RealVector.sub (rV, 0))
      val rankTol = Real.max (1.0e~12, Real.fromInt (Int.max (n, p)) * 2.220446049250313e~14)
      val () =
        if Real.== (r00, 0.0) then
          StatsError.fail (StatsError.RankDeficient, "fixed-effects matrix x has zero rank")
        else
          let
            fun chkRank j =
              if j >= p then ()
              else if Real.abs (RealVector.sub (rV, j * p + j)) <= rankTol * r00 then
                StatsError.fail (StatsError.RankDeficient, "fixed-effects matrix x is rank-deficient")
              else chkRank (j + 1)
          in chkRank 0 end

      val yAdj =
        case oOpt of
          NONE => yv
        | SOME ov => RealVector.tabulate (n, fn i => RealVector.sub (yv, i) - RealVector.sub (ov, i))

      val (terms, q, nTheta, thetaInit0, thetaLo, thetaHi) = expandRandomSpecs (n, random)
      val tmpl = buildSparseTemplate (n, q, terms, wOpt)

      (* Precompute static Z^T W X, Z^T W yAdj, X^T W X, X^T W yAdj, yAdj^T W yAdj *)
      val wxVec = RealVector.tabulate (n * p, fn idx =>
        let val wi = case wOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, idx div p)
        in wi * RealVector.sub (xv, idx) end)
      val wyVec = RealVector.tabulate (n, fn i =>
        let val wi = case wOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
        in wi * RealVector.sub (yAdj, i) end)
      val xtWx = matMulAtB (n, p, p, xv, wxVec)
      val xtWy = matMulAtB (n, p, 1, xv, wyVec)
      val ytWy = dotRV (yAdj, wyVec)

      val ztWxArr = RealArray.array (q * p, 0.0)
      val ztWy = mulZtV (n, q, terms, wyVec)
      val () =
        let
          val nTerms = Vector.length terms
          fun obsLp i =
            if i >= n then ()
            else
              let
                fun kLp k =
                  if k >= nTerms then ()
                  else
                    let
                      val term = Vector.sub (terms, k)
                      val qk = #qk term
                      val m = Vector.sub (#groupIdx term, i)
                      val rowOff = (#colOff term + m * qk) * p
                      val zOff = i * qk
                      val xOff = i * p
                      val zv = #zRaw term
                      fun lLp l =
                        if l >= qk then ()
                        else
                          let
                            val zl = RealVector.sub (zv, zOff + l)
                            val dst = rowOff + l * p
                            fun cLp c =
                              if c >= p then ()
                              else
                                (RealArray.update (ztWxArr, dst + c,
                                   RealArray.sub (ztWxArr, dst + c) + zl * RealVector.sub (wxVec, xOff + c));
                                 cLp (c + 1))
                          in cLp 0; lLp (l + 1) end
                    in lLp 0; kLp (k + 1) end
              in kLp 0; obsLp (i + 1) end
        in obsLp 0 end
      val ztWx = RealArray.vector ztWxArr

      fun evalObj (th : RealVector.vector) : real =
        #deviance (evalLmerCore (reml, n, p, q, xv, yAdj, wOpt, sumLogW, terms, tmpl,
                                 ztWx, ztWy, xtWx, xtWy, ytWy, th))
        handle SparseError.SparseError _ => 1.0e30
             | TensorError.TensorError _ => 1.0e30
             | Domain => 1.0e30

      (* Multi-scale grid check for robust starting theta including boundary 0 *)
      val scales = [0.0, 0.01, 0.1, 0.5, 1.0, 2.0, 5.0]
      fun pickStart ([], bestTh, _) = bestTh
        | pickStart (sc :: scs, bestTh, bestVal) =
            let
              val cand = RealVector.tabulate (nTheta, fn j =>
                clamp (RealVector.sub (thetaLo, j), RealVector.sub (thetaHi, j),
                       sc * RealVector.sub (thetaInit0, j)))
              val v = evalObj cand
            in
              if Real.isFinite v andalso v < bestVal then pickStart (scs, cand, v)
              else pickStart (scs, bestTh, bestVal)
            end
      val thetaStart = pickStart (scales, thetaInit0, evalObj thetaInit0)

      val {params = thetaHat, iterations, ...} =
        runBoxedOptimization {
          objective = evalObj,
          initial = thetaStart,
          lower = thetaLo,
          upper = thetaHi,
          gradTol = 1.0e~10,
          stepTol = 1.0e~13,
          maxIter = maxIter
        }

      (* Compute projected KKT gradient norm to judge optimality cleanly at boundary or interior *)
      val g4 = grad4ptBounded (evalObj, thetaHat, thetaLo, thetaHi)
      val projGradNorm =
        let
          fun lp (j, mx) =
            if j >= nTheta then mx
            else
              let
                val tj = RealVector.sub (thetaHat, j)
                val gj = RealVector.sub (g4, j)
                val atLo = tj <= RealVector.sub (thetaLo, j) + 1.0e~9 andalso gj > 0.0
                val atHi = tj >= RealVector.sub (thetaHi, j) - 1.0e~9 andalso gj < 0.0
                val pg = if atLo orelse atHi then 0.0 else Real.abs gj
              in lp (j + 1, Real.max (mx, pg)) end
        in lp (0, 0.0) end

      val finalEval = evalLmerCore (reml, n, p, q, xv, yAdj, wOpt, sumLogW, terms, tmpl,
                                    ztWx, ztWy, xtWx, xtWy, ytWy, thetaHat)
      val cxxInv = choleskyInvSym (p, #cxx finalEval)
      val sigmaHat = #sigma finalEval
      val sig2 = sigmaHat * sigmaHat
      val phiBase = RealVector.map (fn v => sig2 * v) cxxInv
      val ll = ~0.5 * (#deviance finalEval)
      val nParams = Real.fromInt (p + nTheta + 1)
      val aic = 2.0 * nParams - 2.0 * ll
      val bic = nParams * Math.ln (Real.fromInt n) - 2.0 * ll
      val converged = Real.isFinite ll andalso projGradNorm <= Real.max (1.0e~5, tol * 100.0)
    in
      {
        n = n,
        p = p,
        q = q,
        reml = reml,
        alpha = alpha,
        tol = tol,
        maxIter = maxIter,
        x = xv,
        y = yv,
        yAdj = yAdj,
        weights = wOpt,
        offset = oOpt,
        randomSpecs = random,
        featureNames = fNames,
        terms = terms,
        theta = thetaHat,
        thetaLo = thetaLo,
        thetaHi = thetaHi,
        beta = #beta finalEval,
        uMode = #uMode finalEval,
        bMode = #bMode finalEval,
        sigma = sigmaHat,
        r2 = #r2 finalEval,
        sumLogW = sumLogW,
        logDetA = #logDetA finalEval,
        logDetCxx = #logDetCxx finalEval,
        cxx = #cxx finalEval,
        phiBase = phiBase,
        mxMat = #mxMat finalEval,
        ztWx = ztWx,
        ztWy = ztWy,
        xtWx = xtWx,
        xtWy = xtWy,
        ytWy = ytWy,
        template = tmpl,
        fac = #fac finalEval,
        deviance = #deviance finalEval,
        logLik = ll,
        aic = aic,
        bic = bic,
        gradNorm = projGradNorm,
        iterations = iterations,
        converged = converged
      }
    end

  fun fitLmer spec : lmer_fit =
    translateBoundary (fn () => fitLmerInternal spec)

  (* ---- Satterthwaite & Kenward-Roger Degrees of Freedom ---- *)

  fun evalUnprofiledDeviance (fit : lmer_fit, psi : RealVector.vector) : real =
    let
      val nTheta = RealVector.length (#theta fit)
      val th = RealVector.tabulate (nTheta, fn j => RealVector.sub (psi, j))
      val sig2 = Real.max (1.0e~300, RealVector.sub (psi, nTheta))
      val ev = evalLmerCore (#reml fit, #n fit, #p fit, #q fit, #x fit, #yAdj fit,
                             #weights fit, #sumLogW fit, #terms fit, #template fit,
                             #ztWx fit, #ztWy fit, #xtWx fit, #xtWy fit, #ytWy fit, th)
      val denom = if #reml fit then Real.fromInt (#n fit - #p fit) else Real.fromInt (#n fit)
    in
      (if #reml fit then #logDetA ev + #logDetCxx ev else #logDetA ev)
      - #sumLogW fit
      + denom * (ln2Pi + Math.ln sig2)
      + (#r2 ev) / sig2
    end

  fun computePsiCov (fit : lmer_fit) : int vector * RealVector.vector =
    let
      val nTheta = RealVector.length (#theta fit)
      val m = nTheta + 1
      val sig2 = (#sigma fit) * (#sigma fit)
      val psi = RealVector.tabulate (m, fn j =>
        if j < nTheta then RealVector.sub (#theta fit, j) else sig2)
      val psiLo = RealVector.tabulate (m, fn j =>
        if j < nTheta then RealVector.sub (#thetaLo fit, j) else 1.0e~12)
      val psiHi = RealVector.tabulate (m, fn j =>
        if j < nTheta then RealVector.sub (#thetaHi fit, j) else Real.posInf)

      (* Active parameters away from boundary *)
      val activeIdxs =
        let
          fun collect (j, acc) =
            if j >= m then Vector.fromList (List.rev acc)
            else
              let
                val pj = RealVector.sub (psi, j)
                val lj = RealVector.sub (psiLo, j)
                val hj = RealVector.sub (psiHi, j)
              in
                if pj <= lj + 1.0e~7 orelse pj >= hj - 1.0e~7 then collect (j + 1, acc)
                else collect (j + 1, j :: acc)
              end
        in collect (0, []) end
      val kAct = Vector.length activeIdxs
    in
      if kAct = 0 then (activeIdxs, RealVector.fromList [])
      else
        let
          val hArr = RealArray.array (kAct * kAct, 0.0)
          val psiArr = RealArray.tabulate (m, fn j => RealVector.sub (psi, j))
          val f0 = evalUnprofiledDeviance (fit, psi)
          val step = Vector.tabulate (kAct, fn a =>
            let
              val j = Vector.sub (activeIdxs, a)
              val pj = RealVector.sub (psi, j)
              val h = 1.0e~4 * Real.max (1.0, Real.abs pj)
              val room = Real.min (pj - RealVector.sub (psiLo, j), RealVector.sub (psiHi, j) - pj)
            in Real.min (h, 0.4 * room) end)

          fun fillHess a =
            if a >= kAct then ()
            else
              let
                val ia = Vector.sub (activeIdxs, a)
                val ha = Vector.sub (step, a)
                val pa = RealVector.sub (psi, ia)
                val () = RealArray.update (psiArr, ia, pa + ha)
                val fp = evalUnprofiledDeviance (fit, RealArray.vector psiArr)
                val () = RealArray.update (psiArr, ia, pa - ha)
                val fm = evalUnprofiledDeviance (fit, RealArray.vector psiArr)
                val () = RealArray.update (psiArr, ia, pa)
                val hDiag = (fp - 2.0 * f0 + fm) / (ha * ha)
                val () = RealArray.update (hArr, a * kAct + a, hDiag)
                fun fillOff b =
                  if b >= kAct then ()
                  else
                    let
                      val ib = Vector.sub (activeIdxs, b)
                      val hb = Vector.sub (step, b)
                      val pb = RealVector.sub (psi, ib)
                      val () = (RealArray.update (psiArr, ia, pa + ha); RealArray.update (psiArr, ib, pb + hb))
                      val fpp = evalUnprofiledDeviance (fit, RealArray.vector psiArr)
                      val () = RealArray.update (psiArr, ib, pb - hb)
                      val fpm = evalUnprofiledDeviance (fit, RealArray.vector psiArr)
                      val () = RealArray.update (psiArr, ia, pa - ha)
                      val fmm = evalUnprofiledDeviance (fit, RealArray.vector psiArr)
                      val () = RealArray.update (psiArr, ib, pb + hb)
                      val fmp = evalUnprofiledDeviance (fit, RealArray.vector psiArr)
                      val () = (RealArray.update (psiArr, ia, pa); RealArray.update (psiArr, ib, pb))
                      val hij = (fpp - fpm - fmp + fmm) / (4.0 * ha * hb)
                    in
                      RealArray.update (hArr, a * kAct + b, hij);
                      RealArray.update (hArr, b * kAct + a, hij);
                      fillOff (b + 1)
                    end
              in
                fillOff (a + 1);
                fillHess (a + 1)
              end
          val () = fillHess 0

          (* Observed information I = 0.5 * H => Cov(psi_active) = 2 * H^{-1} *)
          val hMat = T.fromRealVector ([kAct, kAct], RealArray.vector hArr)
          val {values, vectors} = L.eigh {uplo = L.Lower} hMat
          val vals = T.toRealVector values
          val maxEv = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 vals
          val evTol = Real.max (1.0e~12, 1.0e~10 * maxEv)
          val invDiag = RealVector.map (fn ev => if ev > evTol then 2.0 / ev else 0.0) vals
          val scaled = T.mul (vectors, T.fromRealVector ([1, kAct], invDiag))
          val covAct = T.toRealVector (B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0,
                                               a = scaled, b = vectors, beta = 0.0, c = NONE})
        in
          (activeIdxs, covAct)
        end
    end

  fun satterthwaiteDfs (fit : lmer_fit) : real vector =
    let
      val p = #p fit
      val nTheta = RealVector.length (#theta fit)
      val sig2 = (#sigma fit) * (#sigma fit)
      val (activeIdxs, covAct) = computePsiCov fit
      val kAct = Vector.length activeIdxs
      val maxDf = Real.fromInt (Int.max (1, #n fit))

      fun phiAtTheta (th : RealVector.vector) : RealVector.vector =
        let
          val ev = evalLmerCore (#reml fit, #n fit, p, #q fit, #x fit, #yAdj fit,
                                 #weights fit, #sumLogW fit, #terms fit, #template fit,
                                 #ztWx fit, #ztWy fit, #xtWx fit, #xtWy fit, #ytWy fit, th)
          val cxxInv = choleskyInvSym (p, #cxx ev)
        in
          RealVector.map (fn v => sig2 * v) cxxInv
        end

      (* Gradient of Phi_jj w.r.t. each active parameter *)
      val gPhi = Array.array (p * kAct, 0.0)
      val thArr = RealArray.tabulate (nTheta, fn j => RealVector.sub (#theta fit, j))
      fun fillGrad a =
        if a >= kAct then ()
        else
          let val idx = Vector.sub (activeIdxs, a)
          in
            if idx = nTheta then
              let
                fun lp j =
                  if j >= p then ()
                  else (Array.update (gPhi, j * kAct + a, RealVector.sub (#phiBase fit, j * p + j) / sig2); lp (j + 1))
              in lp 0 end
            else
              let
                val tj = RealVector.sub (#theta fit, idx)
                val h = 1.0e~5 * Real.max (1.0, Real.abs tj)
                val room = Real.min (tj - RealVector.sub (#thetaLo fit, idx), RealVector.sub (#thetaHi fit, idx) - tj)
                val hh = Real.min (h, 0.4 * room)
                val () = RealArray.update (thArr, idx, tj + hh)
                val phiP = phiAtTheta (RealArray.vector thArr)
                val () = RealArray.update (thArr, idx, tj - hh)
                val phiM = phiAtTheta (RealArray.vector thArr)
                val () = RealArray.update (thArr, idx, tj)
                fun lp j =
                  if j >= p then ()
                  else
                    let val g = (RealVector.sub (phiP, j * p + j) - RealVector.sub (phiM, j * p + j)) / (2.0 * hh)
                    in Array.update (gPhi, j * kAct + a, g); lp (j + 1) end
              in lp 0 end;
            fillGrad (a + 1)
          end
      val () = fillGrad 0
    in
      Vector.tabulate (p, fn j =>
        let
          val v = RealVector.sub (#phiBase fit, j * p + j)
          fun quadSum (a, acc) =
            if a >= kAct then acc
            else
              let
                val ga = Array.sub (gPhi, j * kAct + a)
                fun inner (b, s) =
                  if b >= kAct then s
                  else inner (b + 1, s + ga * Array.sub (gPhi, j * kAct + b) * RealVector.sub (covAct, a * kAct + b))
              in quadSum (a + 1, inner (0, acc)) end
          val denom = quadSum (0, 0.0)
        in
          if not (Real.isFinite denom) orelse denom <= 1.0e~15 * v * v then maxDf
          else clamp (1.0, maxDf, (2.0 * v * v) / denom)
        end)
    end

  (* Kenward-Roger (1997) bias-adjusted covariance Phi_A and per-coefficient F-df *)
  fun computeKenwardRoger (fit : lmer_fit) : RealVector.vector * real vector =
    let
      val n = #n fit
      val p = #p fit
      val q = #q fit
      val nTheta = RealVector.length (#theta fit)
      val sig2 = (#sigma fit) * (#sigma fit)
      val (activeIdxs, covAct) = computePsiCov fit
      val kAct = Vector.length activeIdxs
      val maxDf = Real.fromInt (Int.max (1, n))
      val phi = #phiBase fit
      val terms = #terms fit
      val nTerms = Vector.length terms
    in
      if kAct = 0 then (phi, Vector.tabulate (p, fn _ => maxDf))
      else
        let
          fun termOfTheta idx =
            let
              fun find k =
                let val t = Vector.sub (terms, k)
                in if idx >= #thetaOff t andalso idx < #thetaOff t + #thetaLen t then t else find (k + 1) end
            in find 0 end

      (* U = Sigma^{-1} X = (1/sigma^2) W (X - Z * Lambda * M_X), [n, p] *)
      val lmx = applyLambdaMat (false, terms, #theta fit, q, p, #mxMat fit)
      val zLmx =
        let
          val arr = RealArray.array (n * p, 0.0)
          fun obs i =
            if i >= n then ()
            else
              let
                fun kLp k =
                  if k >= nTerms then ()
                  else
                    let
                      val term = Vector.sub (terms, k)
                      val qk = #qk term
                      val m = Vector.sub (#groupIdx term, i)
                      val rowBase = #colOff term + m * qk
                      val zOff = i * qk
                      val zv = #zRaw term
                      fun lLp l =
                        if l >= qk then ()
                        else
                          let
                            val zl = RealVector.sub (zv, zOff + l)
                            val srcBase = (rowBase + l) * p
                            val dstBase = i * p
                            fun cLp c =
                              if c >= p then ()
                              else
                                (RealArray.update (arr, dstBase + c,
                                   RealArray.sub (arr, dstBase + c) + zl * RealVector.sub (lmx, srcBase + c));
                                 cLp (c + 1))
                          in cLp 0; lLp (l + 1) end
                    in lLp 0; kLp (k + 1) end
              in kLp 0; obs (i + 1) end
        in obs 0; RealArray.vector arr end

      val uMat = RealVector.tabulate (n * p, fn idx =>
        let
          val i = idx div p
          val wi = case #weights fit of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
        in (wi / sig2) * (RealVector.sub (#x fit, idx) - RealVector.sub (zLmx, idx)) end)

      (* S = Z^T U in [q, p] *)
      val sMat =
        let
          val arr = RealArray.array (q * p, 0.0)
          fun obs i =
            if i >= n then ()
            else
              let
                val uBase = i * p
                fun kLp k =
                  if k >= nTerms then ()
                  else
                    let
                      val term = Vector.sub (terms, k)
                      val qk = #qk term
                      val m = Vector.sub (#groupIdx term, i)
                      val dstRowBase = #colOff term + m * qk
                      val zOff = i * qk
                      val zv = #zRaw term
                      fun lLp l =
                        if l >= qk then ()
                        else
                          let
                            val zl = RealVector.sub (zv, zOff + l)
                            val dstBase = (dstRowBase + l) * p
                            fun cLp c =
                              if c >= p then ()
                              else
                                (RealArray.update (arr, dstBase + c,
                                   RealArray.sub (arr, dstBase + c) + zl * RealVector.sub (uMat, uBase + c));
                                 cLp (c + 1))
                          in cLp 0; lLp (l + 1) end
                    in lLp 0; kLp (k + 1) end
              in kLp 0; obs (i + 1) end
        in obs 0; RealArray.vector arr end

      (* Derivative C'(rho) of unit-scale correlation block for CovCompoundSym / CovAr1 *)
      fun dCorrBlock (term : flat_term) : RealVector.vector =
        let
          val qk = #qk term
          val cs = #covStruct term
          val rhoIdx = #thetaOff term + 1
          val rho = RealVector.sub (#theta fit, rhoIdx)
          val h = 1.0e~5 * Real.max (1.0, Real.abs rho)
          val room = Real.min (rho - RealVector.sub (#thetaLo fit, rhoIdx), RealVector.sub (#thetaHi fit, rhoIdx) - rho)
          val hh = Real.max (1.0e~8, Real.min (h, 0.4 * room))
          val thP = RealVector.tabulate (nTheta, fn i =>
            if i = #thetaOff term then 1.0 else if i = rhoIdx then rho + hh else RealVector.sub (#theta fit, i))
          val thM = RealVector.tabulate (nTheta, fn i =>
            if i = #thetaOff term then 1.0 else if i = rhoIdx then rho - hh else RealVector.sub (#theta fit, i))
          val gP = buildGBlock (cs, qk, thP, #thetaOff term)
          val gM = buildGBlock (cs, qk, thM, #thetaOff term)
        in
          RealVector.tabulate (qk * qk, fn i => (RealVector.sub (gP, i) - RealVector.sub (gM, i)) / (2.0 * hh))
        end

      fun ddGBlock (idx1 : int, idx2 : int) : flat_term * RealVector.vector =
        let
          val term1 = termOfTheta idx1
          val term2 = termOfTheta idx2
          val qk = #qk term1
        in
          if #colOff term1 <> #colOff term2 then
            (term1, RealVector.tabulate (qk * qk, fn _ => 0.0))
          else
            case #covStruct term1 of
              CovUnstructured =>
                let
                  val dt1 = buildDTLinear (CovUnstructured, qk, idx1 - #thetaOff term1)
                  val dt2 = buildDTLinear (CovUnstructured, qk, idx2 - #thetaOff term1)
                  val p12 = matMulABt (qk, qk, qk, dt1, dt2)
                  val p21 = matMulABt (qk, qk, qk, dt2, dt1)
                in (term1, RealVector.tabulate (qk * qk, fn i => RealVector.sub (p12, i) + RealVector.sub (p21, i))) end
            | CovDiag =>
                let
                  val dt1 = buildDTLinear (CovDiag, qk, idx1 - #thetaOff term1)
                  val dt2 = buildDTLinear (CovDiag, qk, idx2 - #thetaOff term1)
                  val p12 = matMulABt (qk, qk, qk, dt1, dt2)
                  val p21 = matMulABt (qk, qk, qk, dt2, dt1)
                in (term1, RealVector.tabulate (qk * qk, fn i => RealVector.sub (p12, i) + RealVector.sub (p21, i))) end
            | cs =>
                let
                  val t1 = RealVector.sub (#theta fit, idx1)
                  val t2 = RealVector.sub (#theta fit, idx2)
                  val h1 = Real.min (1.0e~4 * Real.max (1.0, Real.abs t1),
                                     0.4 * Real.min (t1 - RealVector.sub (#thetaLo fit, idx1), RealVector.sub (#thetaHi fit, idx1) - t1))
                  val h2 = Real.min (1.0e~4 * Real.max (1.0, Real.abs t2),
                                     0.4 * Real.min (t2 - RealVector.sub (#thetaLo fit, idx2), RealVector.sub (#thetaHi fit, idx2) - t2))
                  fun evalG (d1, d2) =
                    let
                      val th = RealVector.tabulate (nTheta, fn i =>
                        let val base = RealVector.sub (#theta fit, i)
                        in (if i = idx1 then base + d1 else base) + (if i = idx2 then d2 else 0.0) end)
                    in buildGBlock (cs, qk, th, #thetaOff term1) end
                  val gpp = evalG (h1, h2)
                  val gpm = evalG (h1, ~h2)
                  val gmp = evalG (~h1, h2)
                  val gmm = evalG (~h1, ~h2)
                in
                  (term1, RealVector.tabulate (qk * qk, fn i =>
                    (RealVector.sub (gpp, i) - RealVector.sub (gpm, i) - RealVector.sub (gmp, i) + RealVector.sub (gmm, i))
                    / (4.0 * h1 * h2)))
                end
        end

      (* Apply block-diagonal M_k to [q, p] matrix `sMat`, producing [q, p] vector (nonzero only in term's rows) *)
      fun applyTermBlock (term : flat_term, matK : RealVector.vector, src : RealVector.vector) : RealVector.vector =
        let
          val qk = #qk term
          val gk = #gk term
          val co = #colOff term
          val out = RealArray.array (q * p, 0.0)
          fun mLp m =
            if m >= gk then ()
            else
              let
                val base = co + m * qk
                fun rLp r =
                  if r >= qk then ()
                  else
                    let
                      fun cLp c =
                        if c >= p then ()
                        else
                          let
                            fun sLp (l, acc) =
                              if l >= qk then acc
                              else sLp (l + 1, acc + RealVector.sub (matK, r * qk + l) * RealVector.sub (src, (base + l) * p + c))
                          in RealArray.update (out, (base + r) * p + c, sLp (0, 0.0)); cLp (c + 1) end
                    in cLp 0; rLp (r + 1) end
              in rLp 0; mLp (m + 1) end
          val () = mLp 0
        in
          RealArray.vector out
        end

      (* Helper: multiply Z * mat ([q, p] -> [n, p]) *)
      fun mulZMat (matQP : RealVector.vector) : RealVector.vector =
        let
          val arr = RealArray.array (n * p, 0.0)
          fun obs i =
            if i >= n then ()
            else
              let
                val dstBase = i * p
                fun kLp k =
                  if k >= nTerms then ()
                  else
                    let
                      val t = Vector.sub (terms, k)
                      val qk = #qk t
                      val m = Vector.sub (#groupIdx t, i)
                      val rowBase = #colOff t + m * qk
                      val zOff = i * qk
                      val zv = #zRaw t
                      fun lLp l =
                        if l >= qk then ()
                        else
                          let
                            val zl = RealVector.sub (zv, zOff + l)
                            val srcBase = (rowBase + l) * p
                            fun cLp c =
                              if c >= p then ()
                              else (RealArray.update (arr, dstBase + c,
                                      RealArray.sub (arr, dstBase + c) + zl * RealVector.sub (matQP, srcBase + c));
                                    cLp (c + 1))
                          in cLp 0; lLp (l + 1) end
                    in lLp 0; kLp (k + 1) end
              in kLp 0; obs (i + 1) end
        in obs 0; RealArray.vector arr end

      (* Helper: multiply Z^T * mat ([n, p] -> [q, p]) *)
      fun mulZtMat (matNP : RealVector.vector) : RealVector.vector =
        let
          val arr = RealArray.array (q * p, 0.0)
          fun obs i =
            if i >= n then ()
            else
              let
                val srcBase = i * p
                fun kLp k =
                  if k >= nTerms then ()
                  else
                    let
                      val t = Vector.sub (terms, k)
                      val qk = #qk t
                      val m = Vector.sub (#groupIdx t, i)
                      val rowBase = #colOff t + m * qk
                      val zOff = i * qk
                      val zv = #zRaw t
                      fun lLp l =
                        if l >= qk then ()
                        else
                          let
                            val zl = RealVector.sub (zv, zOff + l)
                            val dstBase = (rowBase + l) * p
                            fun cLp c =
                              if c >= p then ()
                              else (RealArray.update (arr, dstBase + c,
                                      RealArray.sub (arr, dstBase + c) + zl * RealVector.sub (matNP, srcBase + c));
                                    cLp (c + 1))
                          in cLp 0; lLp (l + 1) end
                    in lLp 0; kLp (k + 1) end
              in kLp 0; obs (i + 1) end
        in obs 0; RealArray.vector arr end

      (* Convert active (theta, sig2) covariance W to rectangular linear variance-component
         parameterization (gamma, sig2), preserving boundary-affected entries of G_abs = sig2 * T T^T *)
      val mAll = nTheta + 1
      val jFullArr = RealArray.array (mAll * kAct, 0.0)
      fun findActCol (targetIdx : int) : int option =
        let
          fun find b =
            if b >= kAct then NONE
            else if Vector.sub (activeIdxs, b) = targetIdx then SOME b
            else find (b + 1)
        in find 0 end
      val sigColOpt = findActCol nTheta
      val () =
        let
          fun fillJ idx =
            if idx >= mAll then ()
            else
              let
                val () =
                  if idx = nTheta then
                    (case sigColOpt of SOME sc => RealArray.update (jFullArr, idx * kAct + sc, 1.0) | NONE => ())
                  else
                    let
                      val term = termOfTheta idx
                      val qk = #qk term
                      val loc = idx - #thetaOff term
                    in
                      case #covStruct term of
                        CovDiag =>
                          let val tj = RealVector.sub (#theta fit, idx)
                          in
                            (case findActCol idx of SOME ac => RealArray.update (jFullArr, idx * kAct + ac, 2.0 * sig2 * tj) | NONE => ());
                            (case sigColOpt of SOME sc => RealArray.update (jFullArr, idx * kAct + sc, tj * tj) | NONE => ())
                          end
                      | CovUnstructured =>
                          let
                            val tMat = buildTBlock (CovUnstructured, qk, #theta fit, #thetaOff term)
                            val gRel = matMulABt (qk, qk, qk, tMat, tMat)
                            fun findRc (j, rem) =
                              let val len = qk - j
                              in if rem < len then (j + rem, j) else findRc (j + 1, rem - len) end
                            val (rA, cA) = findRc (0, loc)
                            val () =
                              case sigColOpt of
                                SOME sc => RealArray.update (jFullArr, idx * kAct + sc, RealVector.sub (gRel, rA * qk + cA))
                              | NONE => ()
                            fun colLp b =
                              if b >= kAct then ()
                              else
                                let val idxB = Vector.sub (activeIdxs, b)
                                in
                                  if idxB >= #thetaOff term andalso idxB < #thetaOff term + #thetaLen term then
                                    let
                                      val dtB = buildDTLinear (CovUnstructured, qk, idxB - #thetaOff term)
                                      val dG = matMulABt (qk, qk, qk, dtB, tMat)
                                      val v = sig2 * (RealVector.sub (dG, rA * qk + cA) + RealVector.sub (dG, cA * qk + rA))
                                    in
                                      RealArray.update (jFullArr, idx * kAct + b, v)
                                    end
                                  else ();
                                  colLp (b + 1)
                                end
                          in colLp 0 end
                      | _ =>
                          if loc = 0 then
                            let val tj = RealVector.sub (#theta fit, idx)
                            in
                              (case findActCol idx of SOME ac => RealArray.update (jFullArr, idx * kAct + ac, 2.0 * sig2 * tj) | NONE => ());
                              (case sigColOpt of SOME sc => RealArray.update (jFullArr, idx * kAct + sc, tj * tj) | NONE => ())
                            end
                          else
                            (case findActCol idx of SOME ac => RealArray.update (jFullArr, idx * kAct + ac, 1.0) | NONE => ())
                    end
              in
                fillJ (idx + 1)
              end
        in fillJ 0 end

      val linIdxs =
        let
          fun collect (idx, acc) =
            if idx >= mAll then Vector.fromList (List.rev acc)
            else
              let
                fun hasNz b =
                  if b >= kAct then false
                  else if Real.abs (RealArray.sub (jFullArr, idx * kAct + b)) > 0.0 then true
                  else hasNz (b + 1)
              in
                collect (idx + 1, if hasNz 0 then idx :: acc else acc)
              end
        in collect (0, []) end
      val mLin = Vector.length linIdxs
    in
      if mLin = 0 then (phi, Vector.tabulate (p, fn _ => maxDf))
      else
        let
          val jMat = RealVector.tabulate (mLin * kAct, fn pos =>
            let val r = Vector.sub (linIdxs, pos div kAct) val c = pos mod kAct
            in RealArray.sub (jFullArr, r * kAct + c) end)
          val jCov = matMulVec (mLin, kAct, kAct, jMat, covAct)
          val covLin = matMulABt (mLin, kAct, mLin, jCov, jMat)

          (* Linearized dG_abs for each active linear variance parameter *)
          fun dGAbsBlock (idx : int) : flat_term * RealVector.vector * bool =
        let
          val term = termOfTheta idx
          val qk = #qk term
          val loc = idx - #thetaOff term
        in
          case #covStruct term of
            CovDiag =>
              let val arr = RealArray.array (qk * qk, 0.0)
              in RealArray.update (arr, loc * qk + loc, 1.0); (term, RealArray.vector arr, true) end
          | CovUnstructured =>
              let
                fun findRc (j, rem) =
                  let val len = qk - j
                  in if rem < len then (j + rem, j) else findRc (j + 1, rem - len) end
                val (r, c) = findRc (0, loc)
                val arr = RealArray.array (qk * qk, 0.0)
              in
                RealArray.update (arr, r * qk + c, 1.0);
                if r <> c then RealArray.update (arr, c * qk + r, 1.0) else ();
                (term, RealArray.vector arr, true)
              end
          | cs =>
              if loc = 0 then
                let
                  val thUnit = RealVector.tabulate (nTheta, fn i =>
                    if i = #thetaOff term then 1.0 else RealVector.sub (#theta fit, i))
                in (term, buildGBlock (cs, qk, thUnit, #thetaOff term), true) end
              else
                let
                  val tau = RealVector.sub (#theta fit, #thetaOff term)
                  val tj = RealVector.sub (#theta fit, idx)
                  val h = 1.0e~5 * Real.max (1.0, Real.abs tj)
                  val room = Real.min (tj - RealVector.sub (#thetaLo fit, idx), RealVector.sub (#thetaHi fit, idx) - tj)
                  val hh = Real.min (h, 0.4 * room)
                  val thP = RealVector.tabulate (nTheta, fn i => if i = idx then tj + hh else RealVector.sub (#theta fit, i))
                  val thM = RealVector.tabulate (nTheta, fn i => if i = idx then tj - hh else RealVector.sub (#theta fit, i))
                  val gP = buildGBlock (cs, qk, thP, #thetaOff term)
                  val gM = buildGBlock (cs, qk, thM, #thetaOff term)
                  val _ = tau
                in (term, RealVector.tabulate (qk * qk, fn i => sig2 * (RealVector.sub (gP, i) - RealVector.sub (gM, i)) / (2.0 * hh)), false) end
        end

      (* Precompute W^{-1} U and Sigma^{-1}(W^{-1} U) for sigma^2 *)
      val wInvU = RealVector.tabulate (n * p, fn idx =>
        let
          val i = idx div p
          val wi = case #weights fit of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
        in RealVector.sub (uMat, idx) / wi end)
      val sigInvWInvU =
        let
          val lamS = applyLambdaMat (true, terms, #theta fit, q, p, sMat)
          val solS = T.toRealVector (S.solveFactorMat (#fac fit, T.fromRealVector ([q, p], lamS)))
          val lSolS = applyLambdaMat (false, terms, #theta fit, q, p, solS)
          val zLSolS = mulZMat lSolS
        in
          RealVector.tabulate (n * p, fn idx =>
            let
              val i = idx div p
              val wi = case #weights fit of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
            in (RealVector.sub (uMat, idx) - wi * RealVector.sub (zLSolS, idx)) / sig2 end)
        end

      fun computeTermInfo (a : int) : {pMat : RealVector.vector, hMat : RealVector.vector,
                                       sigInvSigU : RealVector.vector, zSigInvH : RealVector.vector, isLinear : bool} =
        let
          val idx = Vector.sub (linIdxs, a)
        in
          if idx = nTheta then
            let val pMat = RealVector.map ~ (matMulAtB (n, p, p, uMat, wInvU))
            in {pMat = pMat, hMat = RealVector.fromList [], sigInvSigU = sigInvWInvU, zSigInvH = RealVector.fromList [], isLinear = true} end
          else
            let
              val (term, dGk, isLin) = dGAbsBlock idx
              val hMat = applyTermBlock (term, dGk, sMat)
              val pMat = RealVector.map ~ (matMulAtB (q, p, p, sMat, hMat))
              val zH =
                let
                  val arr = RealArray.array (n * p, 0.0)
                  val qk = #qk term
                  val co = #colOff term
                  val zv = #zRaw term
                  fun obs i =
                    if i >= n then ()
                    else
                      let
                        val m = Vector.sub (#groupIdx term, i)
                        val rowBase = co + m * qk
                        val zOff = i * qk
                        val dstBase = i * p
                        fun lLp l =
                          if l >= qk then ()
                          else
                            let
                              val zl = RealVector.sub (zv, zOff + l)
                              val srcBase = (rowBase + l) * p
                              fun cLp c =
                                if c >= p then ()
                                else (RealArray.update (arr, dstBase + c,
                                        RealArray.sub (arr, dstBase + c) + zl * RealVector.sub (hMat, srcBase + c));
                                      cLp (c + 1))
                            in cLp 0; lLp (l + 1) end
                      in lLp 0; obs (i + 1) end
                in obs 0; RealArray.vector arr end
              val wZh = RealVector.tabulate (n * p, fn idx2 =>
                let val wi = case #weights fit of NONE => 1.0 | SOME wv => RealVector.sub (wv, idx2 div p)
                in wi * RealVector.sub (zH, idx2) end)
              val ztWZh = mulZtMat wZh
              val lamZtWZh = applyLambdaMat (true, terms, #theta fit, q, p, ztWZh)
              val solT = S.solveFactorMat (#fac fit, T.fromRealVector ([q, p], lamZtWZh))
              val lSol = applyLambdaMat (false, terms, #theta fit, q, p, T.toRealVector solT)
              val zLSol = mulZMat lSol
              val sigInvSigU = RealVector.tabulate (n * p, fn idx2 =>
                let val wi = case #weights fit of NONE => 1.0 | SOME wv => RealVector.sub (wv, idx2 div p)
                in (wi * (RealVector.sub (zH, idx2) - RealVector.sub (zLSol, idx2))) / sig2 end)
              val zSigInvH = mulZtMat sigInvSigU
            in
              {pMat = pMat, hMat = hMat, sigInvSigU = sigInvSigU, zSigInvH = zSigInvH, isLinear = isLin}
            end
        end

      val infos = Vector.tabulate (mLin, computeTermInfo)

      (* Accumulate sum_{a,b} W_lin_{ab} (Q_{ab} - P_a Phi P_b - 0.25 R_{ab}) in [p, p] *)
      val corrInner = RealArray.array (p * p, 0.0)
      fun accPair (a, b) =
        if a >= mLin then ()
        else if b >= mLin then accPair (a + 1, 0)
        else
          let
            val w = RealVector.sub (covLin, a * mLin + b)
            val idxA = Vector.sub (linIdxs, a)
            val idxB = Vector.sub (linIdxs, b)
            val infoA = Vector.sub (infos, a)
            val infoB = Vector.sub (infos, b)
            val pA = #pMat infoA
            val pB = #pMat infoB
            val paPhiPb = matMulVec (p, p, p, matMulVec (p, p, p, pA, phi), pB)
            val qAB =
              if idxA = nTheta andalso idxB = nTheta then
                matMulAtB (n, p, p, wInvU, #sigInvSigU infoB)
              else if idxA = nTheta then
                matMulAtB (n, p, p, wInvU, #sigInvSigU infoB)
              else if idxB = nTheta then
                matMulAtB (n, p, p, #sigInvSigU infoA, wInvU)
              else
                matMulAtB (q, p, p, #hMat infoA, #zSigInvH infoB)
            val rAB =
              if idxA = nTheta orelse idxB = nTheta then
                RealVector.tabulate (p * p, fn _ => 0.0)
              else
                let
                  val tA = termOfTheta idxA
                  val tB = termOfTheta idxB
                in
                  if #colOff tA <> #colOff tB then
                    RealVector.tabulate (p * p, fn _ => 0.0)
                  else
                    case #covStruct tA of
                      CovDiag => RealVector.tabulate (p * p, fn _ => 0.0)
                    | CovUnstructured => RealVector.tabulate (p * p, fn _ => 0.0)
                    | _ =>
                        let
                          val locA = idxA - #thetaOff tA
                          val locB = idxB - #thetaOff tB
                        in
                          if locA = 0 andalso locB = 0 then
                            RealVector.tabulate (p * p, fn _ => 0.0)
                          else if locA = 1 andalso locB = 1 then
                            let
                              val (term, ddG) = ddGBlock (idxA, idxB)
                              val ddGS = applyTermBlock (term, ddG, sMat)
                              val stD = matMulAtB (q, p, p, sMat, ddGS)
                            in RealVector.map (fn v => sig2 * v) stD end
                          else
                            let
                              val dC = dCorrBlock tA
                              val dCS = applyTermBlock (tA, dC, sMat)
                            in matMulAtB (q, p, p, sMat, dCS) end
                        end
                end
            fun addK i =
              if i >= p * p then ()
              else
                let val term = w * (RealVector.sub (qAB, i) - RealVector.sub (paPhiPb, i) - 0.25 * RealVector.sub (rAB, i))
                in RealArray.update (corrInner, i, RealArray.sub (corrInner, i) + term); addK (i + 1) end
          in
            addK 0;
            accPair (a, b + 1)
          end
      val () = accPair (0, 0)

      val phiCorr = matMulVec (p, p, p, matMulVec (p, p, p, phi, RealArray.vector corrInner), phi)
      val phiA = RealVector.tabulate (p * p, fn idx =>
        let
          val i = idx div p val j = idx mod p
          val idxT = j * p + i
        in
          0.5 * ((RealVector.sub (phi, idx) + 2.0 * RealVector.sub (phiCorr, idx))
               + (RealVector.sub (phi, idxT) + 2.0 * RealVector.sub (phiCorr, idxT)))
        end)

      (* Per-coefficient Kenward-Roger F degrees of freedom (r = 1) *)
      val dfs = Vector.tabulate (p, fn j =>
        let
          val v0 = RealVector.sub (phi, j * p + j)
        in
          if v0 <= 0.0 then maxDf
          else
            let
              val gVec = Vector.tabulate (mLin, fn a =>
                let
                  val pA = #pMat (Vector.sub (infos, a))
                  val phiPaPhi = matMulVec (p, p, p, matMulVec (p, p, p, phi, pA), phi)
                in ~(RealVector.sub (phiPaPhi, j * p + j)) end)
              fun sumA (a, acc) =
                if a >= mLin then acc
                else
                  let
                    val ga = Vector.sub (gVec, a)
                    fun sumB (b, s) =
                      if b >= mLin then s
                      else sumB (b + 1, s + ga * Vector.sub (gVec, b) * RealVector.sub (covLin, a * mLin + b))
                  in sumA (a + 1, sumB (0, acc)) end
              val a12 = sumA (0, 0.0) / (v0 * v0)
            in
              if not (Real.isFinite a12) orelse a12 <= 1.0e~14 then maxDf
              else
                let
                  val bVal = 3.5 * a12
                  val c1 = ~1.0 / 7.0
                  val c2 = 2.0 / 7.0
                  val c3 = 4.0 / 7.0
                  val d2 = 1.0 - c2 * bVal
                  val d3 = 1.0 - c3 * bVal
                in
                  if d2 <= 1.0e~6 orelse d3 <= 1.0e~6 then 1.0
                  else
                    let
                      val eStar = 1.0 / (1.0 - a12)
                      val vStar = 2.0 * (1.0 + c1 * bVal) / (d2 * d2 * d3)
                      val ratio = vStar / (2.0 * eStar * eStar)
                    in
                      if ratio <= 1.0 + 1.0e~12 then maxDf
                      else clamp (1.0, maxDf, 4.0 + 3.0 / (ratio - 1.0))
                    end
                end
            end
        end)
        in
          (phiA, dfs)
        end
        end
    end

  (* ---- LMER Public Accessors & Inference ---- *)

  fun lmerCovParams (method : df_method) (fit : lmer_fit) : T.f64 =
    translateBoundary (fn () =>
      case method of
        DfAsymptotic => T.fromRealVector ([#p fit, #p fit], #phiBase fit)
      | DfSatterthwaite => T.fromRealVector ([#p fit, #p fit], #phiBase fit)
      | DfKenwardRoger =>
          let val (phiA, _) = computeKenwardRoger fit
          in T.fromRealVector ([#p fit, #p fit], phiA) end)

  fun fixedEffects (method : df_method) (fit : lmer_fit) : fixed_effect_row vector =
    translateBoundary (fn () =>
      let
        val p = #p fit
        val alpha = #alpha fit
        val (cov, dfsOpt) =
          case method of
            DfAsymptotic => (#phiBase fit, NONE)
          | DfSatterthwaite => (#phiBase fit, SOME (satterthwaiteDfs fit))
          | DfKenwardRoger =>
              let val (phiA, dfs) = computeKenwardRoger fit
              in (phiA, SOME dfs) end
      in
        Vector.tabulate (p, fn j =>
          let
            val est = RealVector.sub (#beta fit, j)
            val se = Math.sqrt (Real.max (0.0, RealVector.sub (cov, j * p + j)))
            val stat =
              if se > 0.0 then est / se
              else if Real.== (est, 0.0) then 0.0
              else if est > 0.0 then Real.posInf else Real.negInf
            val dfOpt = case dfsOpt of NONE => NONE | SOME dv => SOME (Vector.sub (dv, j))
            val (pVal, crit) =
              case dfOpt of
                NONE =>
                  let
                    val pv = if not (Real.isFinite stat) then 0.0 else 2.0 * Dist.sf stdNormal (Real.abs stat)
                    val cr = Dist.quantile stdNormal (1.0 - 0.5 * alpha)
                  in (pv, cr) end
              | SOME nu =>
                  let
                    val td = Dist.StudentT {df = nu}
                    val pv = if not (Real.isFinite stat) then 0.0 else 2.0 * Dist.sf td (Real.abs stat)
                    val cr = Dist.quantile td (1.0 - 0.5 * alpha)
                  in (pv, cr) end
          in
            {
              name = Vector.sub (#featureNames fit, j),
              estimate = est,
              se = se,
              df = dfOpt,
              stat = stat,
              pValue = clamp (0.0, 1.0, pVal),
              ciLo = est - crit * se,
              ciHi = est + crit * se
            }
          end)
      end)

  (* Compute diagonal posterior variances of b = Lambda u conditional on y in O(q * nnz(L)) *)
  fun computeCondVarB (q : int, terms : flat_term vector, theta : RealVector.vector,
                       fac : S.spd_factor, scaleVar : real) : RealVector.vector =
    let
      val nTerms = Vector.length terms
      val out = RealArray.array (q, 0.0)
      fun procTerm k =
        if k >= nTerms then ()
        else
          let
            val term = Vector.sub (terms, k)
            val qk = #qk term
            val gk = #gk term
            val co = #colOff term
            val tMat = buildTBlock (#covStruct term, qk, theta, #thetaOff term)
            (* Process in batches of up to 32 groups (32 * qk columns) to bound memory *)
            val grpBatch = Int.max (1, 32 div qk)
            fun batchLoop gStart =
              if gStart >= gk then ()
              else
                let
                  val gEnd = Int.min (gk, gStart + grpBatch)
                  val nCols = (gEnd - gStart) * qk
                  val rhsArr = RealArray.array (q * nCols, 0.0)
                  fun fillRhs (m, cBase) =
                    if m >= gEnd then ()
                    else
                      let
                        val rowBase = co + m * qk
                        fun lLp l =
                          if l >= qk then ()
                          else (RealArray.update (rhsArr, (rowBase + l) * nCols + cBase + l, 1.0); lLp (l + 1))
                      in lLp 0; fillRhs (m + 1, cBase + qk) end
                  val () = fillRhs (gStart, 0)
                  val solT = S.solveFactorMat (fac, T.fromRealVector ([q, nCols], RealArray.vector rhsArr))
                  val solV = T.toRealVector solT
                  fun extract (m, cBase) =
                    if m >= gEnd then ()
                    else
                      let
                        val rowBase = co + m * qk
                        (* Extract qk x qk block of A^{-1}, compute T * A_blk^{-1} * T^T *)
                        val aBlk = RealVector.tabulate (qk * qk, fn idx =>
                          let val r = idx div qk val c = idx mod qk
                          in RealVector.sub (solV, (rowBase + r) * nCols + cBase + c) end)
                        val tA = matMulVec (qk, qk, qk, tMat, aBlk)
                        val bVar = matMulABt (qk, qk, qk, tA, tMat)
                        fun storeL l =
                          if l >= qk then ()
                          else
                            (RealArray.update (out, rowBase + l,
                               Real.max (0.0, scaleVar * RealVector.sub (bVar, l * qk + l)));
                             storeL (l + 1))
                      in storeL 0; extract (m + 1, cBase + qk) end
                in
                  extract (gStart, 0);
                  batchLoop gEnd
                end
          in
            batchLoop 0;
            procTerm (k + 1)
          end
      val () = procTerm 0
    in
      RealArray.vector out
    end

  fun extractRanefBlocks (terms : flat_term vector, bMode : RealVector.vector,
                          condVarAll : RealVector.vector) : random_effect_block vector =
    Vector.map (fn term =>
      let
        val gk = #gk term
        val qk = #qk term
        val co = #colOff term
        val estV = RealVector.tabulate (gk * qk, fn idx => RealVector.sub (bMode, co + idx))
        val cvV = RealVector.tabulate (gk * qk, fn idx => RealVector.sub (condVarAll, co + idx))
      in
        {
          termName = #termName term,
          groupLabels = T.fromVector D.i64 ([gk], #groupLabels term),
          colNames = #colNames term,
          estimates = T.fromRealVector ([gk, qk], estV),
          condVar = T.fromRealVector ([gk, qk], cvV)
        }
      end) terms

  fun extractVarCompBlocks (terms : flat_term vector, theta : RealVector.vector,
                            scaleVar : real, includeResidual : bool) : var_comp_row vector =
    let
      val termRows = Vector.tabulate (Vector.length terms, fn k =>
        let
          val term = Vector.sub (terms, k)
          val qk = #qk term
          val gRel = buildGBlock (#covStruct term, qk, theta, #thetaOff term)
          val gScaled = RealVector.map (fn v => scaleVar * v) gRel
          val sdV = RealVector.tabulate (qk, fn j => Math.sqrt (Real.max (0.0, RealVector.sub (gScaled, j * qk + j))))
          val corrV = RealVector.tabulate (qk * qk, fn idx =>
            let
              val i = idx div qk val j = idx mod qk
              val si = RealVector.sub (sdV, i) val sj = RealVector.sub (sdV, j)
            in
              if i = j then 1.0
              else if si <= 1.0e~15 orelse sj <= 1.0e~15 then 0.0
              else clamp (~1.0, 1.0, RealVector.sub (gScaled, idx) / (si * sj))
            end)
        in
          {
            termName = #termName term,
            colNames = #colNames term,
            cov = T.fromRealVector ([qk, qk], gScaled),
            corr = T.fromRealVector ([qk, qk], corrV),
            sd = T.fromRealVector ([qk], sdV)
          }
        end)
    in
      if not includeResidual then termRows
      else
        let
          val resRow = {
            termName = "Residual",
            colNames = Vector.fromList ["Residual"],
            cov = T.fromRealVector ([1, 1], RealVector.fromList [scaleVar]),
            corr = T.fromRealVector ([1, 1], RealVector.fromList [1.0]),
            sd = T.fromRealVector ([1], RealVector.fromList [Math.sqrt scaleVar])
          }
        in
          Vector.tabulate (Vector.length termRows + 1, fn i =>
            if i < Vector.length termRows then Vector.sub (termRows, i) else resRow)
        end
    end

  fun randomEffects (fit : lmer_fit) : random_effect_block vector =
    translateBoundary (fn () =>
      let
        val sig2 = (#sigma fit) * (#sigma fit)
        val cv = computeCondVarB (#q fit, #terms fit, #theta fit, #fac fit, sig2)
      in
        extractRanefBlocks (#terms fit, #bMode fit, cv)
      end)

  fun varianceComponents (fit : lmer_fit) : var_comp_row vector =
    translateBoundary (fn () =>
      extractVarCompBlocks (#terms fit, #theta fit, (#sigma fit) * (#sigma fit), true))

  fun icc (fit : lmer_fit) : {adjusted : real, unadjusted : real} =
    translateBoundary (fn () =>
      let
        val n = #n fit
        val p = #p fit
        val sig2 = (#sigma fit) * (#sigma fit)
        val terms = #terms fit
        val nTerms = Vector.length terms
        val gMats = Vector.tabulate (nTerms, fn k =>
          let val t = Vector.sub (terms, k)
          in buildGBlock (#covStruct t, #qk t, #theta fit, #thetaOff t) end)
        (* Average random-effect marginal variance: (1/n) * sum_i sum_k z_{ik}^T (sig2 * G_k) z_{ik} *)
        val reVar =
          let
            fun obs (i, acc) =
              if i >= n then acc / Real.fromInt n
              else
                let
                  fun termLp (k, a) =
                    if k >= nTerms then a
                    else
                      let
                        val t = Vector.sub (terms, k)
                        val qk = #qk t
                        val zv = #zRaw t
                        val zOff = i * qk
                        val gk = Vector.sub (gMats, k)
                        fun rLp (r, s) =
                          if r >= qk then s
                          else
                            let
                              val zr = RealVector.sub (zv, zOff + r)
                              fun cLp (c, ss) =
                                if c >= qk then ss
                                else cLp (c + 1, ss + zr * RealVector.sub (gk, r * qk + c) * RealVector.sub (zv, zOff + c))
                            in rLp (r + 1, cLp (0, s)) end
                      in termLp (k + 1, rLp (0, a)) end
                in obs (i + 1, termLp (0, acc)) end
          in sig2 * obs (0, 0.0) end
        (* Fixed-effect linear predictor sample variance Var(X * beta) *)
        val xb = matMulVec (n, p, 1, #x fit, #beta fit)
        val fixVar =
          if n <= 1 then 0.0
          else
            let
              val mean = RealVector.foldl (op +) 0.0 xb / Real.fromInt n
              val ss = RealVector.foldl (fn (v, a) => let val d = v - mean in a + d * d end) 0.0 xb
            in ss / Real.fromInt n end
        val adjDen = reVar + sig2
        val unadjDen = reVar + fixVar + sig2
      in
        {
          adjusted = if adjDen <= 0.0 then 0.0 else reVar / adjDen,
          unadjusted = if unadjDen <= 0.0 then 0.0 else reVar / unadjDen
        }
      end)

  fun remlGradientNorm (fit : lmer_fit) : real = #gradNorm fit

  fun lrtLmer (f1 : lmer_fit, f2 : lmer_fit) : {stat : real, df : int, pValue : real} =
    translateBoundary (fn () =>
      let
        val () =
          if #n f1 <> #n f2 then
            StatsError.fail (StatsError.ShapeMismatch, "lrtLmer requires both models to have the same sample count n")
          else ()
        fun refitMl (f : lmer_fit) : lmer_fit =
          if not (#reml f) then f
          else
            fitLmerInternal {
              reml = false,
              x = T.fromRealVector ([#n f, #p f], #x f),
              y = T.fromRealVector ([#n f], #y f),
              random = #randomSpecs f,
              weights = Option.map (fn v => T.fromRealVector ([#n f], v)) (#weights f),
              offset = Option.map (fn v => T.fromRealVector ([#n f], v)) (#offset f),
              featureNames = SOME (#featureNames f),
              maxIter = #maxIter f,
              tol = #tol f,
              alpha = #alpha f
            }
        val m1 = refitMl f1
        val m2 = refitMl f2
        val k1 = #p m1 + RealVector.length (#theta m1) + 1
        val k2 = #p m2 + RealVector.length (#theta m2) + 1
        val () =
          if k1 = k2 then
            StatsError.fail (StatsError.InvalidInput, "lrtLmer requires nested models with differing parameter counts")
          else ()
        val (red, full, df) = if k1 < k2 then (m1, m2, k2 - k1) else (m2, m1, k1 - k2)
        val stat = Real.max (0.0, 2.0 * (#logLik full - #logLik red))
        val pVal = Dist.sf (Dist.ChiSquare {df = Real.fromInt df}) stat
      in
        {stat = stat, df = df, pValue = clamp (0.0, 1.0, pVal)}
      end)

  fun bootstrapLrtLmer {nBoot : int, seed : Word64.word} {nullFit : lmer_fit, altFit : lmer_fit}
    : {observedStat : real, pValue : real, bootStats : T.f64} =
    translateBoundary (fn () =>
      let
        val () =
          if nBoot <= 0 then
            StatsError.fail (StatsError.InvalidConfig, "nBoot must be >= 1")
          else if nBoot > #maxDraws lim then
            StatsError.fail (StatsError.LimitExceeded, "nBoot exceeds maxDraws limit")
          else if #n nullFit <> #n altFit then
            StatsError.fail (StatsError.ShapeMismatch, "nullFit and altFit must have the same sample count n")
          else ()
        val n = #n nullFit
        val qNull = #q nullFit
        val sameX =
          #p nullFit = #p altFit andalso
          let
            val x1 = #x nullFit
            val x2 = #x altFit
            val len = RealVector.length x1
            fun eq i =
              if i >= len then true
              else Real.== (RealVector.sub (x1, i), RealVector.sub (x2, i)) andalso eq (i + 1)
          in RealVector.length x2 = len andalso eq 0 end
        val useMl = not sameX orelse #reml nullFit <> #reml altFit
        fun ensureFit (f : lmer_fit) =
          if useMl andalso #reml f then
            fitLmerInternal {
              reml = false,
              x = T.fromRealVector ([#n f, #p f], #x f),
              y = T.fromRealVector ([#n f], #y f),
              random = #randomSpecs f,
              weights = Option.map (fn v => T.fromRealVector ([#n f], v)) (#weights f),
              offset = Option.map (fn v => T.fromRealVector ([#n f], v)) (#offset f),
              featureNames = SOME (#featureNames f),
              maxIter = #maxIter f,
              tol = #tol f,
              alpha = #alpha f
            }
          else f
        val mNull = ensureFit nullFit
        val mAlt = ensureFit altFit
        val obsStat = Real.max (0.0, 2.0 * (#logLik mAlt - #logLik mNull))
        val xbNull = matMulVec (n, #p mNull, 1, #x mNull, #beta mNull)
        val sigNull = #sigma mNull
        val stdNorm = Dist.Normal {mu = 0.0, sigma = 1.0}
        val statsArr = RealArray.array (nBoot, 0.0)

        fun simFitOnce (f : lmer_fit, yStar : RealVector.vector) : real =
          let
            val yAdjStar =
              case #offset f of
                NONE => yStar
              | SOME ov => RealVector.tabulate (n, fn i => RealVector.sub (yStar, i) - RealVector.sub (ov, i))
            val wyStar = RealVector.tabulate (n, fn i =>
              let val wi = case #weights f of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
              in wi * RealVector.sub (yAdjStar, i) end)
            val ztWyStar = mulZtV (n, #q f, #terms f, wyStar)
            val xtWyStar = matMulAtB (n, #p f, 1, #x f, wyStar)
            val ytWyStar = dotRV (yAdjStar, wyStar)
            fun obj th =
              #deviance (evalLmerCore (#reml f, n, #p f, #q f, #x f, yAdjStar, #weights f, #sumLogW f,
                                       #terms f, #template f, #ztWx f, ztWyStar, #xtWx f, xtWyStar, ytWyStar, th))
              handle SparseError.SparseError _ => 1.0e30
                   | TensorError.TensorError _ => 1.0e30
                   | Domain => 1.0e30
            val {objective = devStar, ...} =
              runBoxedOptimization {
                objective = obj,
                initial = #theta f,
                lower = #thetaLo f,
                upper = #thetaHi f,
                gradTol = 1.0e~7,
                stepTol = 1.0e~10,
                maxIter = Int.min (200, #maxIter f)
              }
          in
            ~0.5 * devStar
          end

        fun bootLoop (bIdx, g, geCount) =
          if bIdx >= nBoot then geCount
          else
            let
              val (uStarV, g1) = Dist.sampleN stdNorm (qNull, g)
              val bStarV = applyLambdaMat (false, #terms mNull, #theta mNull, qNull, 1,
                                           RealVector.map (fn z => sigNull * z) uStarV)
              val zbStar = mulZb (n, #terms mNull, bStarV)
              val (epsV, g2) = Dist.sampleN stdNorm (n, g1)
              val yStar = RealVector.tabulate (n, fn i =>
                let
                  val off = case #offset mNull of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)
                  val wi = case #weights mNull of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
                in
                  off + RealVector.sub (xbNull, i) + RealVector.sub (zbStar, i)
                  + (sigNull / Math.sqrt wi) * RealVector.sub (epsV, i)
                end)
              val llNullStar = simFitOnce (mNull, yStar)
              val llAltStar = simFitOnce (mAlt, yStar)
              val statB = Real.max (0.0, 2.0 * (llAltStar - llNullStar))
              val () = RealArray.update (statsArr, bIdx, statB)
              val nextGe = if statB >= obsStat then geCount + 1 else geCount
            in
              bootLoop (bIdx + 1, g2, nextGe)
            end
        val geCount = bootLoop (0, Random.fromSeed seed, 0)
        val pVal = Real.fromInt (geCount + 1) / Real.fromInt (nBoot + 1)
      in
        {
          observedStat = obsStat,
          pValue = clamp (0.0, 1.0, pVal),
          bootStats = T.fromRealVector ([nBoot], RealArray.vector statsArr)
        }
      end)

  fun predictLmer (fit : lmer_fit) {xNew, randomNew, allowNewLevels, offsetNew}
    : {mean : T.f64, fixedOnly : T.f64, seFixed : T.f64} =
    translateBoundary (fn () =>
      let
        val (mNew, pNew) =
          case T.shape xNew of
            [r, c] => (r, c)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "xNew must be a 2-D [m, p] tensor")
        val () =
          if mNew <= 0 then StatsError.fail (StatsError.EmptyData, "xNew cannot be empty")
          else if pNew <> #p fit then StatsError.fail (StatsError.ShapeMismatch, "xNew column count mismatch")
          else ()
        val xv = T.toRealVector xNew
        val () = checkFiniteVec ("xNew", xv)
        val oOpt = checkOptVec ("offsetNew", mNew, offsetNew)
        val xb = matMulVec (mNew, pNew, 1, xv, #beta fit)
        val fixedArr = RealArray.tabulate (mNew, fn i =>
          RealVector.sub (xb, i) + (case oOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)))
        val seArr = RealArray.tabulate (mNew, fn i =>
          let
            val rowOff = i * pNew
            fun rLp (r, acc) =
              if r >= pNew then Math.sqrt (Real.max (0.0, acc))
              else
                let
                  val xr = RealVector.sub (xv, rowOff + r)
                  fun cLp (c, s) =
                    if c >= pNew then s
                    else cLp (c + 1, s + xr * RealVector.sub (#phiBase fit, r * pNew + c) * RealVector.sub (xv, rowOff + c))
                in rLp (r + 1, cLp (0, acc)) end
          in rLp (0, 0.0) end)
        val meanArr = RealArray.tabulate (mNew, fn i => RealArray.sub (fixedArr, i))
        val () =
          case randomNew of
            NONE => ()
          | SOME specs =>
              let
                val terms = #terms fit
                val keyAndZ = extractPredictKeys (mNew, specs, terms)
                val nTerms = Vector.length terms
                fun addTerm k =
                  if k >= nTerms then ()
                  else
                    let
                      val term = Vector.sub (terms, k)
                      val qk = #qk term
                      val co = #colOff term
                      val (keys, zv) = Vector.sub (keyAndZ, k)
                      fun addObs i =
                        if i >= mNew then ()
                        else
                          let val key = Vector.sub (keys, i)
                          in
                            case lookupKeyTuple (#keyTuples term, key) of
                              NONE =>
                                if allowNewLevels then addObs (i + 1)
                                else StatsError.fail (StatsError.InvalidInput, "unseen group level in randomNew with allowNewLevels = false")
                            | SOME grpIdx =>
                                let
                                  val bOff = co + grpIdx * qk
                                  val zOff = i * qk
                                  fun dotL (l, acc) =
                                    if l >= qk then acc
                                    else dotL (l + 1, acc + RealVector.sub (zv, zOff + l) * RealVector.sub (#bMode fit, bOff + l))
                                in
                                  RealArray.update (meanArr, i, RealArray.sub (meanArr, i) + dotL (0, 0.0));
                                  addObs (i + 1)
                                end
                          end
                    in addObs 0; addTerm (k + 1) end
              in
                addTerm 0
              end
      in
        {
          mean = T.fromRealVector ([mNew], RealArray.vector meanArr),
          fixedOnly = T.fromRealVector ([mNew], RealArray.vector fixedArr),
          seFixed = T.fromRealVector ([mNew], RealArray.vector seArr)
        }
      end)

  fun summaryLmer (fit : lmer_fit) =
    {
      n = #n fit,
      p = #p fit,
      q = #q fit,
      nGroups = Vector.map #gk (#terms fit),
      reml = #reml fit,
      sigma = #sigma fit,
      logLik = #logLik fit,
      deviance = #deviance fit,
      aic = #aic fit,
      bic = #bic fit,
      remlGradientNorm = #gradNorm fit,
      iterations = #iterations fit,
      converged = #converged fit
    }

  fun lmerParams (fit : lmer_fit) : T.f64 = T.fromRealVector ([#p fit], #beta fit)

  fun lmerFitted (fit : lmer_fit) : T.f64 =
    let
      val n = #n fit
      val p = #p fit
      val xb = matMulVec (n, p, 1, #x fit, #beta fit)
      val zb = mulZb (n, #terms fit, #bMode fit)
    in
      T.fromRealVector ([n], RealVector.tabulate (n, fn i =>
        let val oVal = case #offset fit of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)
        in oVal + RealVector.sub (xb, i) + RealVector.sub (zb, i) end))
    end

  fun lmerResiduals (fit : lmer_fit) : T.f64 =
    let
      val fitted = T.toRealVector (lmerFitted fit)
    in
      T.fromRealVector ([#n fit], RealVector.tabulate (#n fit, fn i =>
        RealVector.sub (#y fit, i) - RealVector.sub (fitted, i)))
    end

  (* ---- Shared GLM Family & Link Helpers for GLMER & GEE ---- *)

  datatype eff_link = datatype StatsInternal.eff_link

  fun isUnitIntervalFamily (fam : Glm.family) : bool =
    case fam of
      Glm.FamBinomial => true
    | Glm.FamQuasiBinomial => true
    | _ => false

  fun resolveLink (fam : Glm.family, l : Glm.link) : eff_link =
    let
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
             | _ => StatsError.fail (StatsError.UnsupportedOperation, "family is not supported in MixedEffects"))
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
          ELLogit => if not (isUnitIntervalFamily fam) then StatsError.fail (StatsError.InvalidConfig, "LinkLogit only valid for Binomial") else ()
        | ELProbit => if not (isUnitIntervalFamily fam) then StatsError.fail (StatsError.InvalidConfig, "LinkProbit only valid for Binomial") else ()
        | ELCloglog => if not (isUnitIntervalFamily fam) then StatsError.fail (StatsError.InvalidConfig, "LinkCloglog only valid for Binomial") else ()
        | ELCauchit => if not (isUnitIntervalFamily fam) then StatsError.fail (StatsError.InvalidConfig, "LinkCauchit only valid for Binomial") else ()
        | _ => ()
    in el end

  val linkInv = StatsInternal.linkInv
  val linkDeriv = StatsInternal.linkDeriv

  fun varianceFn (fam : Glm.family, mu : real) : real =
    case fam of
      Glm.FamGaussian => 1.0
    | Glm.FamBinomial => Real.max (1.0e~30, mu * (1.0 - mu))
    | Glm.FamQuasiBinomial => Real.max (1.0e~30, mu * (1.0 - mu))
    | Glm.FamPoisson => Real.max (1.0e~30, mu)
    | Glm.FamQuasiPoisson => Real.max (1.0e~30, mu)
    | Glm.FamNegBin (SOME th) => Real.max (1.0e~30, mu + mu * mu / th)
    | Glm.FamGamma => Real.max (1.0e~30, mu * mu)
    | Glm.FamInverseGaussian => Real.max (1.0e~30, mu * mu * mu)
    | _ => 1.0

  fun validMuForFamily (fam : Glm.family, mu : real) : bool =
    Real.isFinite mu andalso
    (case fam of
       Glm.FamGaussian => true
     | Glm.FamBinomial => mu > 0.0 andalso mu < 1.0
     | Glm.FamQuasiBinomial => mu > 0.0 andalso mu < 1.0
     | _ => mu > 0.0)

  fun obsLogLik (fam : Glm.family, y : real, mu : real, mTrial : real, w : real, phi : real) : real =
    if w <= 0.0 then 0.0
    else
      case fam of
        Glm.FamGaussian =>
          let val d = y - mu
          in ~0.5 * (Math.ln (2.0 * Math.pi * phi / w) + w * d * d / phi) end
      | Glm.FamBinomial =>
          let
            val lcomb = Special.lgamma (mTrial + 1.0) - Special.lgamma (y + 1.0) - Special.lgamma (mTrial - y + 1.0)
            val t1 = if y <= 0.0 then 0.0 else y * Math.ln mu
            val t2 = if mTrial - y <= 0.0 then 0.0 else (mTrial - y) * Math.ln (1.0 - mu)
          in w * (lcomb + t1 + t2) end
      | Glm.FamQuasiBinomial =>
          let
            val t1 = if y <= 0.0 then 0.0 else y * Math.ln mu
            val t2 = if mTrial - y <= 0.0 then 0.0 else (mTrial - y) * Math.ln (1.0 - mu)
          in (w / phi) * (t1 + t2) end
      | Glm.FamPoisson =>
          let val t1 = if y <= 0.0 then 0.0 else y * Math.ln mu
          in w * (t1 - mu - Special.lgamma (y + 1.0)) end
      | Glm.FamQuasiPoisson =>
          let val t1 = if y <= 0.0 then 0.0 else y * Math.ln mu
          in (w / phi) * (t1 - mu) end
      | Glm.FamNegBin (SOME th) =>
          let
            val t1 = Special.lgamma (y + th) - Special.lgamma th - Special.lgamma (y + 1.0)
            val t2 = th * Math.ln (th / (mu + th))
            val t3 = if y <= 0.0 then 0.0 else y * Math.ln (mu / (mu + th))
          in w * (t1 + t2 + t3) end
      | Glm.FamGamma =>
          let
            val k = 1.0 / phi
            val wk = w * k
          in wk * Math.ln (wk / mu) + (wk - 1.0) * Math.ln y - wk * y / mu - Special.lgamma wk end
      | Glm.FamInverseGaussian =>
          let val d = y - mu
          in ~0.5 * (Math.ln (2.0 * Math.pi * phi * y * y * y / w) + w * d * d / (phi * mu * mu * y)) end
      | _ => 0.0

  fun familyHasEstimatedPhi (fam : Glm.family) : bool =
    case fam of
      Glm.FamGaussian => true
    | Glm.FamGamma => true
    | Glm.FamInverseGaussian => true
    | Glm.FamQuasiBinomial => true
    | Glm.FamQuasiPoisson => true
    | _ => false

  fun checkGlmFamilySupported (fam : Glm.family) : unit =
    case fam of
      Glm.FamGaussian => ()
    | Glm.FamBinomial => ()
    | Glm.FamQuasiBinomial => ()
    | Glm.FamPoisson => ()
    | Glm.FamQuasiPoisson => ()
    | Glm.FamNegBin (SOME th) =>
        if not (Real.isFinite th) orelse th <= 0.0 then
          StatsError.fail (StatsError.InvalidDistribution, "NegativeBinomial theta must be finite and > 0")
        else ()
    | Glm.FamGamma => ()
    | Glm.FamInverseGaussian => ()
    | _ => StatsError.fail (StatsError.UnsupportedOperation, "family is not supported in MixedEffects")

  (* ---- GLMER: Inner PIRLS + Outer Laplace / AGHQ ---- *)

  fun fitGlmerInternal {family, link, nAgq, x, y, trials, weights, offset, random, featureNames, maxIter, tol, alpha} : glmer_fit =
    let
      val () = checkGlmFamilySupported family
      val el = resolveLink (family, link)
      val () = checkAlpha ("alpha", alpha)
      val () = checkTolMaxIter (tol, maxIter)
      val () =
        if nAgq < 1 then StatsError.fail (StatsError.InvalidConfig, "nAgq must be >= 1")
        else if nAgq > 101 then StatsError.fail (StatsError.LimitExceeded, "nAgq exceeds limit")
        else ()
      val (n, p, xv, yv, fNames) = checkDesignAndY (x, y, featureNames)
      val trOpt = checkOptVec ("trials", n, trials)
      val wOpt = checkOptVec ("weights", n, weights)
      val oOpt = checkOptVec ("offset", n, offset)
      val (terms, q, nTheta, thetaInit0, thetaLo, thetaHi) = expandRandomSpecs (n, random)
      val () =
        if nAgq > 1 then
          if Vector.length terms <> 1 orelse #qk (Vector.sub (terms, 0)) <> 1 then
            StatsError.fail (StatsError.InvalidConfig, "nAgq > 1 requires a single scalar random-intercept grouping factor")
          else ()
        else ()

      val hasPhi = familyHasEstimatedPhi family

      (* Initial GLM fit ignoring random effects *)
      val glm0 = Glm.fit {
        family = family, link = link, x = x, y = y,
        trials = trials, weights = weights, offset = offset,
        xInflate = NONE, featureNames = featureNames,
        covType = Regression.CovClassical, maxIter = Int.max (50, maxIter),
        tol = Real.min (1.0e~8, tol), alpha = alpha
      }
      val beta0 = RealVector.tabulate (p, fn j => #estimate (Vector.sub (Glm.coefTable glm0, j)))
      val phi0 = Real.max (1.0e~4, #dispersion (Glm.summary glm0))

      val tmpl = buildSparseTemplate (n, q, terms, wOpt)
      val activePairs = #activePairs tmpl
      val nPairs = Vector.length activePairs
      val nTerms = Vector.length terms
      val blkOff = #blkOff tmpl

      (* Fast map (b1, b2) -> pairIdx *)
      val pairIndexLookup =
        let
          val tbl = Array.array (#nBlks tmpl, [] : (int * int) list)
          fun fill idx =
            if idx >= nPairs then ()
            else
              let val pr = Vector.sub (activePairs, idx)
              in Array.update (tbl, #blk1 pr, (#blk2 pr, idx) :: Array.sub (tbl, #blk1 pr)); fill (idx + 1) end
          val () = fill 0
        in
          Array.tabulate (#nBlks tmpl, fn b1 =>
            let val lst = Array.sub (tbl, b1)
            in Vector.fromList (List.rev lst) end)
        end

      fun findPairIdx (b1 : int, b2 : int) : int =
        let
          val v = Array.sub (pairIndexLookup, b1)
          val len = Vector.length v
          fun lp i =
            let val (c, idx) = Vector.sub (v, i)
            in if c = b2 then idx else lp (i + 1) end
        in lp 0 end

      (* Precompute Gauss-Hermite nodes/weights if nAgq > 1 *)
      val ghOpt =
        if nAgq > 1 then
          let
            val gh = Integrate.gaussHermite nAgq
            val grpObsLists =
              let
                val term = Vector.sub (terms, 0)
                val gk = #gk term
                val arr = Array.array (gk, [] : int list)
                fun lp i =
                  if i >= n then ()
                  else
                    let val m = Vector.sub (#groupIdx term, i)
                    in Array.update (arr, m, i :: Array.sub (arr, m)); lp (i + 1) end
                val () = lp 0
              in Vector.tabulate (gk, fn m => Vector.fromList (List.rev (Array.sub (arr, m)))) end
          in SOME (#nodes gh, #weights gh, grpObsLists) end
        else NONE

      (* Inner PIRLS given (beta, theta, phi, uInit) -> (uMode, logLikObs, logDetHuu, fac, wGn) *)
      fun solveInnerPirls (beta : RealVector.vector, theta : RealVector.vector, phi : real,
                           uStart : RealVector.vector)
        : (RealVector.vector * real * real * S.spd_factor * RealVector.vector) option =
        let
          val xb = matMulVec (n, p, 1, xv, beta)
          val etaFix = RealVector.tabulate (n, fn i =>
            RealVector.sub (xb, i) + (case oOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)))

          fun evalCond (u : RealVector.vector)
            : (real * RealVector.vector * RealVector.vector * RealVector.vector) option =
            let
              val b = applyLambdaMat (false, terms, theta, q, 1, u)
              val zb = mulZb (n, terms, b)
              val gEta = RealArray.array (n, 0.0)
              val wGn = RealArray.array (n, 0.0)
              fun obsLp (i, llAcc) =
                if i >= n then SOME (llAcc, RealArray.vector gEta, RealArray.vector wGn, b)
                else
                  let
                    val etai = RealVector.sub (etaFix, i) + RealVector.sub (zb, i)
                  in
                    case linkInv (el, etai) of
                      NONE => NONE
                    | SOME mui =>
                        if not (validMuForFamily (family, mui)) then NONE
                        else
                          let
                            val wi = case wOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
                            val mi = case trOpt of NONE => 1.0 | SOME tv => RealVector.sub (tv, i)
                            val yi = RealVector.sub (yv, i)
                            val di = linkDeriv (el, etai, mui)
                            val vi = varianceFn (family, mui)
                            val (gi, wgni) =
                              case (family, el) of
                                (Glm.FamBinomial, ELLogit) =>
                                  ((wi / phi) * (yi - mi * mui), (wi / phi) * mi * di)
                              | (Glm.FamQuasiBinomial, ELLogit) =>
                                  ((wi / phi) * (yi - mi * mui), (wi / phi) * mi * di)
                              | _ =>
                                  ((wi / phi) * ((yi - mi * mui) * di) / vi,
                                   (wi / phi) * (mi * di * di) / vi)
                            val lli = obsLogLik (family, yi, mui, mi, wi, phi)
                          in
                            if not (Real.isFinite lli andalso Real.isFinite gi andalso Real.isFinite wgni) then NONE
                            else (
                              RealArray.update (gEta, i, gi);
                              RealArray.update (wGn, i, Real.max (0.0, wgni));
                              obsLp (i + 1, llAcc + lli)
                            )
                          end
                  end
            in
              case obsLp (0, 0.0) of
                NONE => NONE
              | SOME (llObs, gE, wG, b) => SOME (0.5 * dotRV (u, u) - llObs, gE, wG, b)
            end

          fun buildHuuFactor (wGn : RealVector.vector) : S.spd_factor =
            let
              val blockArrs = Vector.tabulate (nPairs, fn prIdx =>
                let
                  val pr = Vector.sub (activePairs, prIdx)
                  val q1 = #qk (Vector.sub (terms, #k1 pr))
                  val q2 = #qk (Vector.sub (terms, #k2 pr))
                in RealArray.array (q1 * q2, 0.0) end)
              fun accObs i =
                if i >= n then ()
                else
                  let val wi = RealVector.sub (wGn, i)
                  in
                    if wi <= 0.0 then accObs (i + 1)
                    else
                      let
                        fun k1Lp k1 =
                          if k1 >= nTerms then ()
                          else
                            let
                              val t1 = Vector.sub (terms, k1)
                              val m1 = Vector.sub (#groupIdx t1, i)
                              val b1 = Vector.sub (blkOff, k1) + m1
                              val q1 = #qk t1
                              val z1 = #zRaw t1
                              val off1 = i * q1
                              fun k2Lp k2 =
                                if k2 >= nTerms then ()
                                else
                                  let
                                    val t2 = Vector.sub (terms, k2)
                                    val m2 = Vector.sub (#groupIdx t2, i)
                                    val b2 = Vector.sub (blkOff, k2) + m2
                                    val q2 = #qk t2
                                    val z2 = #zRaw t2
                                    val off2 = i * q2
                                    val (arr, swap) =
                                      if b1 <= b2 then (Vector.sub (blockArrs, findPairIdx (b1, b2)), false)
                                      else (Vector.sub (blockArrs, findPairIdx (b2, b1)), true)
                                    fun upd (r, c, v) =
                                      let val idx = if swap then c * q1 + r else r * q2 + c
                                      in RealArray.update (arr, idx, RealArray.sub (arr, idx) + v) end
                                    fun lp1 lr =
                                      if lr >= q1 then ()
                                      else
                                        let
                                          val wz1 = wi * RealVector.sub (z1, off1 + lr)
                                          fun lp2 lc =
                                            if lc >= q2 then ()
                                            else (upd (lr, lc, wz1 * RealVector.sub (z2, off2 + lc)); lp2 (lc + 1))
                                        in lp2 0; lp1 (lr + 1) end
                                  in lp1 0; k2Lp (k2 + 1) end
                            in k2Lp k1; k1Lp (k1 + 1) end
                      in k1Lp 0; accObs (i + 1) end
                  end
              val () = accObs 0
              val blocks = Vector.map RealArray.vector blockArrs
              val huuCsr = buildSparseAFromWeights (tmpl, terms, theta, SOME blocks)
            in
              S.factorizeSparseSpd (#symbolic tmpl, huuCsr)
            end

          fun pirlsLoop (u : RealVector.vector, iter : int) =
            case evalCond u of
              NONE => NONE
            | SOME (qVal, gEta, wGn, _) =>
                let
                  val ztG = mulZtV (n, q, terms, gEta)
                  val lamZtG = applyLambdaMat (true, terms, theta, q, 1, ztG)
                  val gradQ = RealVector.tabulate (q, fn i => RealVector.sub (u, i) - RealVector.sub (lamZtG, i))
                  val gNorm = normInfRV gradQ
                  val fac = buildHuuFactor wGn
                in
                  if gNorm <= 1.0e~10 orelse iter >= 40 then
                    let
                      val logDetH = S.logDetFactor fac
                      val llObs = 0.5 * dotRV (u, u) - qVal
                    in
                      SOME (u, llObs, logDetH, fac, wGn)
                    end
                  else
                    let
                      val stepVec = S.solveFactor (fac, Vector.tabulate (q, fn i => ~(RealVector.sub (gradQ, i))))
                      val step = RealVector.tabulate (q, fn i => Vector.sub (stepVec, i))
                      fun lineSearch (alphaStep : real, tries : int) =
                        if tries >= 25 then (u, false)
                        else
                          let
                            val uCand = RealVector.tabulate (q, fn i =>
                              RealVector.sub (u, i) + alphaStep * RealVector.sub (step, i))
                          in
                            case evalCond uCand of
                              NONE => lineSearch (0.5 * alphaStep, tries + 1)
                            | SOME (qNew, _, _, _) =>
                                if qNew <= qVal + 1.0e~12 then (uCand, true)
                                else lineSearch (0.5 * alphaStep, tries + 1)
                          end
                      val (uNext, ok) = lineSearch (1.0, 0)
                    in
                      if not ok orelse normInfRV (RealVector.tabulate (q, fn i =>
                           RealVector.sub (uNext, i) - RealVector.sub (u, i))) <= 1.0e~12 then
                        let
                          val logDetH = S.logDetFactor fac
                          val llObs = 0.5 * dotRV (u, u) - qVal
                        in
                          SOME (u, llObs, logDetH, fac, wGn)
                        end
                      else
                        pirlsLoop (uNext, iter + 1)
                    end
                end
        in
          case evalCond uStart of
            SOME _ => pirlsLoop (uStart, 0)
          | NONE =>
              if normInfRV uStart > 0.0 then pirlsLoop (RealVector.tabulate (q, fn _ => 0.0), 0)
              else NONE
        end

      (* Outer objective in params = [theta (nTheta), beta (p), logPhi (if hasPhi)] *)
      val dOuter = nTheta + p + (if hasPhi then 1 else 0)
      val outInit = RealVector.tabulate (dOuter, fn j =>
        if j < nTheta then RealVector.sub (thetaInit0, j)
        else if j < nTheta + p then RealVector.sub (beta0, j - nTheta)
        else Math.ln phi0)
      val outLo = RealVector.tabulate (dOuter, fn j =>
        if j < nTheta then RealVector.sub (thetaLo, j) else Real.negInf)
      val outHi = RealVector.tabulate (dOuter, fn j =>
        if j < nTheta then RealVector.sub (thetaHi, j) else Real.posInf)

      val lastU = ref (RealVector.tabulate (q, fn _ => 0.0))

      fun evalOuter (pars : RealVector.vector) : real =
        let
          val th = RealVector.tabulate (nTheta, fn j => RealVector.sub (pars, j))
          val be = RealVector.tabulate (p, fn j => RealVector.sub (pars, nTheta + j))
          val phi = if hasPhi then safeExp (clamp (~20.0, 20.0, RealVector.sub (pars, nTheta + p))) else 1.0
        in
          case solveInnerPirls (be, th, phi, !lastU) of
            NONE => 1.0e30
          | SOME (uMode, llObs, logDetH, _, wGn) =>
              let
                val () = lastU := uMode
              in
                case ghOpt of
                  NONE =>
                    (* Laplace negative marginal log-likelihood *)
                    ~(llObs - 0.5 * dotRV (uMode, uMode) - 0.5 * logDetH)
                | SOME (nodes, ghW, grpObsLists) =>
                    (* Adaptive Gauss-Hermite Quadrature over 1-D groups *)
                    let
                      val term = Vector.sub (terms, 0)
                      val gk = #gk term
                      val tau = RealVector.sub (th, 0)
                      val zv = #zRaw term
                      val xb = matMulVec (n, p, 1, xv, be)
                      val nNodes = RealVector.length nodes
                      fun grpLoop (m, totalLogLik) =
                        if m >= gk then ~totalLogLik
                        else
                          let
                            val obsIdx = Vector.sub (grpObsLists, m)
                            val nObsM = Vector.length obsIdx
                            val uM = RealVector.sub (uMode, m)
                            fun sumWgn (k, acc) =
                              if k >= nObsM then acc
                              else
                                let
                                  val i = Vector.sub (obsIdx, k)
                                  val zi = RealVector.sub (zv, i)
                                in sumWgn (k + 1, acc + RealVector.sub (wGn, i) * zi * zi) end
                            val hm = 1.0 + tau * tau * sumWgn (0, 0.0)
                            val sm = 1.0 / Math.sqrt (Real.max (1.0e~30, hm))
                            val logTerms = RealArray.array (nNodes, Real.negInf)
                            fun nodeLoop (r, maxLog) =
                              if r >= nNodes then maxLog
                              else
                                let
                                  val tr = RealVector.sub (nodes, r)
                                  val wr = RealVector.sub (ghW, r)
                                  val uR = uM + sqrt2 * sm * tr
                                  val bR = tau * uR
                                  fun obsSum (k, acc) =
                                    if k >= nObsM then SOME acc
                                    else
                                      let
                                        val i = Vector.sub (obsIdx, k)
                                        val off = case oOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)
                                        val etai = off + RealVector.sub (xb, i) + RealVector.sub (zv, i) * bR
                                      in
                                        case linkInv (el, etai) of
                                          NONE => NONE
                                        | SOME mui =>
                                            if not (validMuForFamily (family, mui)) then NONE
                                            else
                                              let
                                                val wi = case wOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
                                                val mi = case trOpt of NONE => 1.0 | SOME tv => RealVector.sub (tv, i)
                                              in obsSum (k + 1, acc + obsLogLik (family, RealVector.sub (yv, i), mui, mi, wi, phi)) end
                                      end
                                  val lt =
                                    case obsSum (0, 0.0) of
                                      NONE => Real.negInf
                                    | SOME sObs => Math.ln wr + sObs - 0.5 * uR * uR + tr * tr
                                  val () = RealArray.update (logTerms, r, lt)
                                in
                                  nodeLoop (r + 1, if lt > maxLog then lt else maxLog)
                                end
                            val peak = nodeLoop (0, Real.negInf)
                          in
                            if not (Real.isFinite peak) then 1.0e30
                            else
                              let
                                fun sumExp (r, acc) =
                                  if r >= nNodes then acc
                                  else
                                    let val lt = RealArray.sub (logTerms, r)
                                    in if not (Real.isFinite lt) then sumExp (r + 1, acc)
                                       else sumExp (r + 1, acc + Math.exp (lt - peak)) end
                                val logSum = peak + Math.ln (Real.max (1.0e~300, sumExp (0, 0.0)))
                                val logLm = Math.ln (sm / sqrtPi) + logSum
                              in
                                grpLoop (m + 1, totalLogLik + logLm)
                              end
                          end
                    in
                      grpLoop (0, 0.0)
                    end
              end
        end

      val {params = optPars, objective = negLL, iterations, ...} =
        runBoxedOptimization {
          objective = evalOuter,
          initial = outInit,
          lower = outLo,
          upper = outHi,
          gradTol = Real.min (1.0e~7, tol),
          stepTol = 1.0e~12,
          maxIter = maxIter
        }

      val gOuter = grad4ptBounded (evalOuter, optPars, outLo, outHi)
      val projGradOuter =
        let
          fun lp (j, mx) =
            if j >= dOuter then mx
            else
              let
                val pj = RealVector.sub (optPars, j)
                val gj = RealVector.sub (gOuter, j)
                val atLo = pj <= RealVector.sub (outLo, j) + 1.0e~9 andalso gj > 0.0
                val atHi = pj >= RealVector.sub (outHi, j) - 1.0e~9 andalso gj < 0.0
                val pg = if atLo orelse atHi then 0.0 else Real.abs gj
              in lp (j + 1, Real.max (mx, pg)) end
        in lp (0, 0.0) end

      val thetaHat = RealVector.tabulate (nTheta, fn j => RealVector.sub (optPars, j))
      val betaHat = RealVector.tabulate (p, fn j => RealVector.sub (optPars, nTheta + j))
      val phiHat = if hasPhi then safeExp (clamp (~20.0, 20.0, RealVector.sub (optPars, nTheta + p))) else 1.0

      val (uHat, _, _, facFinal, wGnFinal) =
        case solveInnerPirls (betaHat, thetaHat, phiHat, !lastU) of
          SOME res => res
        | NONE => StatsError.fail (StatsError.ConvergenceFailure, "inner PIRLS failed at final GLMER parameters")

      val bHat = applyLambdaMat (false, terms, thetaHat, q, 1, uHat)
      val condVar = computeCondVarB (q, terms, thetaHat, facFinal, 1.0)

      (* Marginal fixed-effect covariance via Schur complement C_xx = H_bb - H_ub^T H_uu^{-1} H_ub *)
      val wxGn = RealVector.tabulate (n * p, fn idx =>
        RealVector.sub (wGnFinal, idx div p) * RealVector.sub (xv, idx))
      val hbb = matMulAtB (n, p, p, xv, wxGn)
      val ztWxGnArr = RealArray.array (q * p, 0.0)
      val () =
        let
          fun obs i =
            if i >= n then ()
            else
              let
                fun kLp k =
                  if k >= nTerms then ()
                  else
                    let
                      val term = Vector.sub (terms, k)
                      val qk = #qk term
                      val m = Vector.sub (#groupIdx term, i)
                      val rowBase = (#colOff term + m * qk) * p
                      val zOff = i * qk
                      val xOff = i * p
                      val zv = #zRaw term
                      fun lLp l =
                        if l >= qk then ()
                        else
                          let
                            val zl = RealVector.sub (zv, zOff + l)
                            val dst = rowBase + l * p
                            fun cLp c =
                              if c >= p then ()
                              else (RealArray.update (ztWxGnArr, dst + c,
                                      RealArray.sub (ztWxGnArr, dst + c) + zl * RealVector.sub (wxGn, xOff + c));
                                    cLp (c + 1))
                          in cLp 0; lLp (l + 1) end
                    in lLp 0; kLp (k + 1) end
              in kLp 0; obs (i + 1) end
        in obs 0 end
      val hub = applyLambdaMat (true, terms, thetaHat, q, p, RealArray.vector ztWxGnArr)
      val huuInvHub = T.toRealVector (S.solveFactorMat (facFinal, T.fromRealVector ([q, p], hub)))
      val schur = matMulAtB (q, p, p, hub, huuInvHub)
      val cxxGlm = RealVector.tabulate (p * p, fn idx => RealVector.sub (hbb, idx) - RealVector.sub (schur, idx))
      val covBeta =
        let
          val mCxx = symMat (p, cxxGlm)
          val invV =
            (let
               val chol = L.cholesky {uplo = L.Lower} mCxx
               val invT = L.choleskyInv {uplo = L.Lower} chol
             in
               T.toRealVector invT
             end)
            handle _ =>
              StatsError.fail (StatsError.ConvergenceFailure,
                "degenerate Fisher information matrix (complete separation or singular covariance)")
          fun diagOk j =
            if j >= p then true
            else
              let val d = RealVector.sub (invV, j * p + j)
              in Real.isFinite d andalso d > 0.0 andalso diagOk (j + 1) end
        in
          if diagOk 0 then invV
          else StatsError.fail (StatsError.ConvergenceFailure,
                 "degenerate Fisher information matrix (complete separation or singular covariance)")
        end

      val logLik = ~negLL
      val dev = ~2.0 * logLik
      val nParams = Real.fromInt dOuter
      val aic = 2.0 * nParams - 2.0 * logLik
      val bic = nParams * Math.ln (Real.fromInt n) - 2.0 * logLik
      val converged = Real.isFinite logLik andalso projGradOuter <= Real.max (1.0e~3, tol * 1.0e3)
    in
      {
        n = n,
        p = p,
        q = q,
        family = family,
        link = link,
        nAgq = nAgq,
        alpha = alpha,
        x = xv,
        y = yv,
        trials = trOpt,
        weights = wOpt,
        offset = oOpt,
        featureNames = fNames,
        terms = terms,
        theta = thetaHat,
        beta = betaHat,
        uMode = uHat,
        bMode = bHat,
        condVar = condVar,
        covBeta = covBeta,
        dispersion = phiHat,
        logLik = logLik,
        deviance = dev,
        aic = aic,
        bic = bic,
        iterations = iterations,
        converged = converged
      }
    end

  fun fitGlmer spec : glmer_fit =
    translateBoundary (fn () => fitGlmerInternal spec)

  fun glmerFixedEffects (fit : glmer_fit) : fixed_effect_row vector =
    let
      val p = #p fit
      val alpha = #alpha fit
      val crit = Dist.quantile stdNormal (1.0 - 0.5 * alpha)
    in
      Vector.tabulate (p, fn j =>
        let
          val est = RealVector.sub (#beta fit, j)
          val se = Math.sqrt (Real.max (0.0, RealVector.sub (#covBeta fit, j * p + j)))
          val stat = if se > 0.0 then est / se else 0.0
          val pVal = if se > 0.0 then 2.0 * Dist.sf stdNormal (Real.abs stat) else 1.0
        in
          {
            name = Vector.sub (#featureNames fit, j),
            estimate = est,
            se = se,
            df = NONE,
            stat = stat,
            pValue = clamp (0.0, 1.0, pVal),
            ciLo = est - crit * se,
            ciHi = est + crit * se
          }
        end)
    end

  fun glmerRandomEffects (fit : glmer_fit) : random_effect_block vector =
    extractRanefBlocks (#terms fit, #bMode fit, #condVar fit)

  fun glmerVarianceComponents (fit : glmer_fit) : var_comp_row vector =
    extractVarCompBlocks (#terms fit, #theta fit, 1.0, false)

  fun glmerSummary (fit : glmer_fit) =
    {
      n = #n fit,
      p = #p fit,
      q = #q fit,
      nGroups = Vector.map #gk (#terms fit),
      nAgq = #nAgq fit,
      dispersion = #dispersion fit,
      logLik = #logLik fit,
      deviance = #deviance fit,
      aic = #aic fit,
      bic = #bic fit,
      iterations = #iterations fit,
      converged = #converged fit
    }

  fun predictGlmer (fit : glmer_fit) {xNew, randomNew, allowNewLevels, offsetNew, kind}
    : {value : T.f64, fixedOnly : T.f64, seFixed : T.f64} =
    translateBoundary (fn () =>
      let
        val () =
          if kind <> "response" andalso kind <> "link" then
            StatsError.fail (StatsError.InvalidConfig, "predictGlmer kind must be \"response\" or \"link\"")
          else ()
        val el = resolveLink (#family fit, #link fit)
        val (mNew, pNew) =
          case T.shape xNew of
            [r, c] => (r, c)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "xNew must be a 2-D [m, p] tensor")
        val () =
          if mNew <= 0 then StatsError.fail (StatsError.EmptyData, "xNew cannot be empty")
          else if pNew <> #p fit then StatsError.fail (StatsError.ShapeMismatch, "xNew column count mismatch")
          else ()
        val xv = T.toRealVector xNew
        val () = checkFiniteVec ("xNew", xv)
        val oOpt = checkOptVec ("offsetNew", mNew, offsetNew)
        val xb = matMulVec (mNew, pNew, 1, xv, #beta fit)
        val etaFix = RealArray.tabulate (mNew, fn i =>
          RealVector.sub (xb, i) + (case oOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)))
        val etaCond = RealArray.tabulate (mNew, fn i => RealArray.sub (etaFix, i))
        val () =
          case randomNew of
            NONE => ()
          | SOME specs =>
              let
                val terms = #terms fit
                val keyAndZ = extractPredictKeys (mNew, specs, terms)
                val nTerms = Vector.length terms
                fun addTerm k =
                  if k >= nTerms then ()
                  else
                    let
                      val term = Vector.sub (terms, k)
                      val qk = #qk term
                      val co = #colOff term
                      val (keys, zv) = Vector.sub (keyAndZ, k)
                      fun addObs i =
                        if i >= mNew then ()
                        else
                          case lookupKeyTuple (#keyTuples term, Vector.sub (keys, i)) of
                            NONE =>
                              if allowNewLevels then addObs (i + 1)
                              else StatsError.fail (StatsError.InvalidInput, "unseen group level in randomNew with allowNewLevels = false")
                          | SOME grpIdx =>
                              let
                                val bOff = co + grpIdx * qk
                                val zOff = i * qk
                                fun dotL (l, acc) =
                                  if l >= qk then acc
                                  else dotL (l + 1, acc + RealVector.sub (zv, zOff + l) * RealVector.sub (#bMode fit, bOff + l))
                              in
                                RealArray.update (etaCond, i, RealArray.sub (etaCond, i) + dotL (0, 0.0));
                                addObs (i + 1)
                              end
                    in addObs 0; addTerm (k + 1) end
              in addTerm 0 end

        val seLink = RealVector.tabulate (mNew, fn i =>
          let
            val rowOff = i * pNew
            fun rLp (r, acc) =
              if r >= pNew then Math.sqrt (Real.max (0.0, acc))
              else
                let
                  val xr = RealVector.sub (xv, rowOff + r)
                  fun cLp (c, s) =
                    if c >= pNew then s
                    else cLp (c + 1, s + xr * RealVector.sub (#covBeta fit, r * pNew + c) * RealVector.sub (xv, rowOff + c))
                in rLp (r + 1, cLp (0, acc)) end
          in rLp (0, 0.0) end)

        fun mapEta e =
          if kind = "link" then e
          else
            case linkInv (el, e) of
              SOME m => m
            | NONE => StatsError.fail (StatsError.InvalidInput, "inverse link out of domain in predictGlmer")

        val outFix = RealVector.tabulate (mNew, fn i => mapEta (RealArray.sub (etaFix, i)))
        val outVal = RealVector.tabulate (mNew, fn i => mapEta (RealArray.sub (etaCond, i)))
        val outSe = RealVector.tabulate (mNew, fn i =>
          let val seL = RealVector.sub (seLink, i)
          in if kind = "link" then seL else Real.abs (linkDeriv (el, RealArray.sub (etaFix, i), RealVector.sub (outFix, i))) * seL end)
      in
        {
          value = T.fromRealVector ([mNew], outVal),
          fixedOnly = T.fromRealVector ([mNew], outFix),
          seFixed = T.fromRealVector ([mNew], outSe)
        }
      end)

  (* ---- GEE: Liang-Zeger Generalized Estimating Equations ---- *)

  fun unitQuasiLik (fam : Glm.family, y : real, mu : real, mTrial : real) : real =
    case fam of
      Glm.FamGaussian => let val d = y - mu in ~0.5 * d * d end
    | Glm.FamBinomial =>
        let
          val t1 = if y <= 0.0 then 0.0 else y * Math.ln mu
          val t2 = if mTrial - y <= 0.0 then 0.0 else (mTrial - y) * Math.ln (1.0 - mu)
        in t1 + t2 end
    | Glm.FamQuasiBinomial =>
        let
          val t1 = if y <= 0.0 then 0.0 else y * Math.ln mu
          val t2 = if mTrial - y <= 0.0 then 0.0 else (mTrial - y) * Math.ln (1.0 - mu)
        in t1 + t2 end
    | Glm.FamPoisson =>
        (if y <= 0.0 then 0.0 else y * Math.ln mu) - mu
    | Glm.FamQuasiPoisson =>
        (if y <= 0.0 then 0.0 else y * Math.ln mu) - mu
    | Glm.FamNegBin (SOME th) =>
        let
          val t1 = if y <= 0.0 then 0.0 else y * Math.ln (mu / (mu + th))
          val t2 = th * Math.ln (th / (mu + th))
        in t1 + t2 end
    | Glm.FamGamma => ~(Math.ln mu + y / mu)
    | Glm.FamInverseGaussian => let val d = y - mu in ~0.5 * (d * d) / (mu * mu * y) end
    | _ => 0.0

  fun fitGeeInternal {family, link, corrStruct, x, y, group, time, trials, weights, offset, featureNames, maxIter, tol, alpha} : gee_fit =
    let
      val () = checkGlmFamilySupported family
      val el = resolveLink (family, link)
      val () = checkAlpha ("alpha", alpha)
      val () = checkTolMaxIter (tol, maxIter)
      val (n, p, xv, yv, fNames) = checkDesignAndY (x, y, featureNames)
      val grpRaw = checkI64Vec ("group", n, group)
      val timeOpt = Option.map (fn t => checkI64Vec ("time", n, t)) time
      val trOpt = checkOptVec ("trials", n, trials)
      val wOpt = checkOptVec ("weights", n, weights)
      val oOpt = checkOptVec ("offset", n, offset)

      (* Build sorted clusters: order rows by (group, time or original row) *)
      val order = Array.tabulate (n, fn i => i)
      fun cmpRow (i, j) =
        let
          val gi = Vector.sub (grpRaw, i) val gj = Vector.sub (grpRaw, j)
        in
          if Int64.< (gi, gj) then LESS
          else if Int64.> (gi, gj) then GREATER
          else
            case timeOpt of
              NONE => Int.compare (i, j)
            | SOME tv =>
                let val ti = Vector.sub (tv, i) val tj = Vector.sub (tv, j)
                in if Int64.< (ti, tj) then LESS else if Int64.> (ti, tj) then GREATER else Int.compare (i, j) end
        end
      fun sortOrder (lo, hi) =
        if hi - lo <= 1 then ()
        else
          let
            val mid = lo + (hi - lo) div 2
            val () = (sortOrder (lo, mid); sortOrder (mid, hi))
            val tmp = Array.array (hi - lo, 0)
            fun merge (i, j, k) =
              if i >= mid andalso j >= hi then ()
              else if i >= mid then (Array.update (tmp, k, Array.sub (order, j)); merge (i, j + 1, k + 1))
              else if j >= hi then (Array.update (tmp, k, Array.sub (order, i)); merge (i + 1, j, k + 1))
              else
                let val oi = Array.sub (order, i) val oj = Array.sub (order, j)
                in
                  case cmpRow (oi, oj) of
                    GREATER => (Array.update (tmp, k, oj); merge (i, j + 1, k + 1))
                  | _ => (Array.update (tmp, k, oi); merge (i + 1, j, k + 1))
                end
            val () = merge (lo, mid, 0)
            fun cp k = if k >= hi - lo then () else (Array.update (order, lo + k, Array.sub (tmp, k)); cp (k + 1))
          in cp 0 end
      val () = sortOrder (0, n)

      (* Extract clusters as row-index vectors *)
      val clusters =
        let
          fun collect (pos, curStart, acc) =
            if pos >= n then
              Vector.tabulate (n - curStart, fn k => Array.sub (order, curStart + k)) :: acc
            else if pos > 0 andalso Vector.sub (grpRaw, Array.sub (order, pos)) <> Vector.sub (grpRaw, Array.sub (order, pos - 1)) then
              let val cl = Vector.tabulate (pos - curStart, fn k => Array.sub (order, curStart + k))
              in collect (pos + 1, pos, cl :: acc) end
            else collect (pos + 1, curStart, acc)
        in Vector.fromList (List.rev (collect (0, 0, []))) end
      val nClusters = Vector.length clusters
      val () =
        if nClusters > #maxGroups lim then
          StatsError.fail (StatsError.LimitExceeded, "number of clusters exceeds maxGroups limit")
        else ()

      val minCl = Vector.foldl (fn (cl, mn) => Int.min (mn, Vector.length cl)) n clusters
      val maxCl = Vector.foldl (fn (cl, mx) => Int.max (mx, Vector.length cl)) 0 clusters

      (* Map time values to wave indices 0 .. mMax - 1 for Unstruct, or verify uniqueness within clusters *)
      val (mMax, clusterPos) =
        case timeOpt of
          NONE =>
            (maxCl, Vector.map (fn cl => Vector.tabulate (Vector.length cl, fn j => j)) clusters)
        | SOME tv =>
            let
              (* Validate strictly increasing times within each cluster *)
              val () = Vector.app (fn cl =>
                let
                  val len = Vector.length cl
                  fun chk j =
                    if j + 1 >= len then ()
                    else if Vector.sub (tv, Vector.sub (cl, j)) = Vector.sub (tv, Vector.sub (cl, j + 1)) then
                      StatsError.fail (StatsError.InvalidInput, "duplicate time value within a GEE cluster")
                    else chk (j + 1)
                in chk 0 end) clusters
              (* Collect unique sorted times across dataset *)
              val tArr = Array.tabulate (n, fn i => Vector.sub (tv, i))
              fun sortT (lo, hi) =
                if hi - lo <= 1 then ()
                else
                  let
                    val mid = lo + (hi - lo) div 2
                    val () = (sortT (lo, mid); sortT (mid, hi))
                    val tmp = Array.array (hi - lo, Int64.fromInt 0)
                    fun merge (i, j, k) =
                      if i >= mid andalso j >= hi then ()
                      else if i >= mid then (Array.update (tmp, k, Array.sub (tArr, j)); merge (i, j + 1, k + 1))
                      else if j >= hi then (Array.update (tmp, k, Array.sub (tArr, i)); merge (i + 1, j, k + 1))
                      else
                        let val vi = Array.sub (tArr, i) val vj = Array.sub (tArr, j)
                        in if Int64.<= (vi, vj) then (Array.update (tmp, k, vi); merge (i + 1, j, k + 1))
                           else (Array.update (tmp, k, vj); merge (i, j + 1, k + 1)) end
                    val () = merge (lo, mid, 0)
                    fun cp k = if k >= hi - lo then () else (Array.update (tArr, lo + k, Array.sub (tmp, k)); cp (k + 1))
                  in cp 0 end
              val () = sortT (0, n)
              fun dedup (i, prev, acc) =
                if i >= n then Vector.fromList (List.rev acc)
                else
                  let val v = Array.sub (tArr, i)
                  in if i = 0 orelse v <> prev then dedup (i + 1, v, v :: acc) else dedup (i + 1, prev, acc) end
              val uniqT = dedup (0, Int64.fromInt 0, [])
              val nt = Vector.length uniqT
              fun findT t =
                let
                  fun bs (lo, hi) =
                    let val mid = lo + (hi - lo) div 2 val mv = Vector.sub (uniqT, mid)
                    in if mv = t then mid else if Int64.< (t, mv) then bs (lo, mid - 1) else bs (mid + 1, hi) end
                in bs (0, nt - 1) end
              val cPos = Vector.map (fn cl =>
                Vector.tabulate (Vector.length cl, fn j => findT (Vector.sub (tv, Vector.sub (cl, j))))) clusters
            in
              (nt, cPos)
            end

      val () =
        case corrStruct of
          Unstruct =>
            if mMax > 500 then
              StatsError.fail (StatsError.LimitExceeded, "Unstruct GEE cluster/wave dimension exceeds 500")
            else ()
        | _ => ()

      (* Initial beta from independence GLM *)
      val glm0 = Glm.fit {
        family = family, link = link, x = x, y = y,
        trials = trials, weights = weights, offset = offset,
        xInflate = NONE, featureNames = featureNames,
        covType = Regression.CovClassical, maxIter = Int.max (50, maxIter),
        tol = Real.min (1.0e~8, tol), alpha = alpha
      }
      val beta0 = RealVector.tabulate (p, fn j => #estimate (Vector.sub (Glm.coefTable glm0, j)))

      fun rowWeight (i : int) : real =
        case wOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)

      fun powRealInf (a : real, k : IntInf.int) : real =
        if IntInf.<= (k, IntInf.fromInt 0) then 1.0
        else if IntInf.> (k, IntInf.fromInt 1000000) then 0.0
        else
          let
            val two = IntInf.fromInt 2
            val zero = IntInf.fromInt 0
            fun lp (base, exp, acc) =
              if IntInf.<= (exp, zero) then acc
              else
                let
                  val acc' = if IntInf.mod (exp, two) = zero then acc else acc * base
                in lp (base * base, IntInf.div (exp, two), acc') end
          in lp (a, k, 1.0) end

      fun evalMeanAndResid (beta : RealVector.vector)
        : (RealVector.vector * RealVector.vector * RealVector.vector * RealVector.vector * real) option =
        let
          val xb = matMulVec (n, p, 1, xv, beta)
          val muArr = RealArray.array (n, 0.0)
          val dArr = RealArray.array (n, 0.0)
          val vArr = RealArray.array (n, 1.0)
          val rArr = RealArray.array (n, 0.0)
          fun loop (i, sumR2, nEff) =
            if i >= n then
              let val phi = Real.max (1.0e~12, sumR2 / Real.fromInt (Int.max (1, nEff - p)))
              in SOME (RealArray.vector muArr, RealArray.vector dArr, RealArray.vector vArr, RealArray.vector rArr, phi) end
            else
              let
                val off = case oOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)
                val etai = off + RealVector.sub (xb, i)
              in
                case linkInv (el, etai) of
                  NONE => NONE
                | SOME mui =>
                    if not (validMuForFamily (family, mui)) then NONE
                    else
                      let
                        val wi = rowWeight i
                        val mi = case trOpt of NONE => 1.0 | SOME tv => RealVector.sub (tv, i)
                        val yi = RealVector.sub (yv, i)
                        val di = linkDeriv (el, etai, mui)
                        val vi = varianceFn (family, mui)
                      in
                        RealArray.update (muArr, i, mui);
                        RealArray.update (dArr, i, mi * di);
                        if wi <= 0.0 then (
                          RealArray.update (vArr, i, 1.0);
                          RealArray.update (rArr, i, 0.0);
                          loop (i + 1, sumR2, nEff)
                        ) else
                          let
                            val vEff = mi * vi / wi
                            val ri = (yi - mi * mui) / Math.sqrt vEff
                          in
                            RealArray.update (vArr, i, vEff);
                            RealArray.update (rArr, i, ri);
                            loop (i + 1, sumR2 + ri * ri, nEff + 1)
                          end
                      end
              end
        in
          loop (0, 0.0, 0)
        end

      fun estimateWorkingCorr (rVec : RealVector.vector, phi : real) : real option * RealVector.vector =
        case corrStruct of
          Indep =>
            (NONE, RealVector.tabulate (mMax * mMax, fn idx => if idx div mMax = idx mod mMax then 1.0 else 0.0))
        | Exch =>
            let
              fun accCl (cIdx, sumProd, nPairsAcc) =
                if cIdx >= nClusters then (sumProd, nPairsAcc)
                else
                  let
                    val cl = Vector.sub (clusters, cIdx)
                    val m = Vector.length cl
                    fun jLp (j, sp, np) =
                      if j >= m then (sp, np)
                      else
                        let val rowJ = Vector.sub (cl, j)
                        in
                          if rowWeight rowJ <= 0.0 then jLp (j + 1, sp, np)
                          else
                            let
                              val rj = RealVector.sub (rVec, rowJ)
                              fun kLp (k, s, c) =
                                if k >= m then (s, c)
                                else
                                  let val rowK = Vector.sub (cl, k)
                                  in
                                    if rowWeight rowK <= 0.0 then kLp (k + 1, s, c)
                                    else kLp (k + 1, s + rj * RealVector.sub (rVec, rowK), c + 1)
                                  end
                              val (sp', np') = kLp (j + 1, sp, np)
                            in jLp (j + 1, sp', np') end
                        end
                    val (sp, np) = jLp (0, sumProd, nPairsAcc)
                  in accCl (cIdx + 1, sp, np) end
              val (sp, np) = accCl (0, 0.0, 0)
              val denom = phi * Real.fromInt (Int.max (1, np - p))
              val loA = if maxCl <= 1 then ~0.99 else ~1.0 / Real.fromInt (maxCl - 1) + 1.0e~4
              val rawA = if np = 0 orelse denom <= 0.0 then 0.0 else sp / denom
              val a = clamp (loA, 1.0 - 1.0e~4, rawA)
              val rMat = RealVector.tabulate (mMax * mMax, fn idx => if idx div mMax = idx mod mMax then 1.0 else a)
            in
              (SOME a, rMat)
            end
        | Ar1 =>
            let
              val oneInf = IntInf.fromInt 1
              fun accCl (cIdx, sumProd, nAdj) =
                if cIdx >= nClusters then (sumProd, nAdj)
                else
                  let
                    val cl = Vector.sub (clusters, cIdx)
                    val m = Vector.length cl
                    fun jLp (j, sp, na) =
                      if j + 1 >= m then (sp, na)
                      else
                        let
                          val row0 = Vector.sub (cl, j)
                          val row1 = Vector.sub (cl, j + 1)
                        in
                          if rowWeight row0 <= 0.0 orelse rowWeight row1 <= 0.0 then jLp (j + 1, sp, na)
                          else
                            let
                              val r0 = RealVector.sub (rVec, row0)
                              val r1 = RealVector.sub (rVec, row1)
                              val gap =
                                case timeOpt of
                                  NONE => oneInf
                                | SOME tv => IntInf.abs (IntInf.- (Int64.toLarge (Vector.sub (tv, row1)),
                                                                   Int64.toLarge (Vector.sub (tv, row0))))
                            in
                              if gap = oneInf then jLp (j + 1, sp + r0 * r1, na + 1)
                              else jLp (j + 1, sp, na)
                            end
                        end
                    val (sp, na) = jLp (0, sumProd, nAdj)
                  in accCl (cIdx + 1, sp, na) end
              val (sp, na) = accCl (0, 0.0, 0)
              val denom = phi * Real.fromInt (Int.max (1, na - p))
              val rawA = if na = 0 orelse denom <= 0.0 then 0.0 else sp / denom
              val a = clamp (~1.0 + 1.0e~4, 1.0 - 1.0e~4, rawA)
              val rMat = RealVector.tabulate (mMax * mMax, fn idx =>
                let val i = idx div mMax val j = idx mod mMax
                in if i = j then 1.0 else powRealInf (a, IntInf.fromInt (Int.abs (i - j))) end)
            in
              (SOME a, rMat)
            end
        | Unstruct =>
            let
              val sumArr = RealArray.array (mMax * mMax, 0.0)
              val cntArr = Array.array (mMax * mMax, 0)
              fun accCl cIdx =
                if cIdx >= nClusters then ()
                else
                  let
                    val cl = Vector.sub (clusters, cIdx)
                    val pos = Vector.sub (clusterPos, cIdx)
                    val m = Vector.length cl
                    fun jLp j =
                      if j >= m then ()
                      else
                        let val rowJ = Vector.sub (cl, j)
                        in
                          if rowWeight rowJ <= 0.0 then jLp (j + 1)
                          else
                            let
                              val rj = RealVector.sub (rVec, rowJ)
                              val pj = Vector.sub (pos, j)
                              fun kLp k =
                                if k >= m then ()
                                else
                                  let val rowK = Vector.sub (cl, k)
                                  in
                                    if rowWeight rowK <= 0.0 then kLp (k + 1)
                                    else
                                      let
                                        val rk = RealVector.sub (rVec, rowK)
                                        val pk = Vector.sub (pos, k)
                                        val idx = pj * mMax + pk
                                        val idxT = pk * mMax + pj
                                      in
                                        RealArray.update (sumArr, idx, RealArray.sub (sumArr, idx) + rj * rk);
                                        Array.update (cntArr, idx, Array.sub (cntArr, idx) + 1);
                                        if pj <> pk then (
                                          RealArray.update (sumArr, idxT, RealArray.sub (sumArr, idxT) + rj * rk);
                                          Array.update (cntArr, idxT, Array.sub (cntArr, idxT) + 1)
                                        ) else ();
                                        kLp (k + 1)
                                      end
                                  end
                            in kLp (j + 1); jLp (j + 1) end
                        end
                  in jLp 0; accCl (cIdx + 1) end
              val () = accCl 0
              val rawMat = RealVector.tabulate (mMax * mMax, fn idx =>
                let val i = idx div mMax val j = idx mod mMax
                in
                  if i = j then 1.0
                  else
                    let val c = Array.sub (cntArr, idx)
                        val denC = if c > p + 1 then Real.fromInt (c - p) else Real.fromInt c
                    in if c = 0 then 0.0 else clamp (~0.99, 0.99, RealArray.sub (sumArr, idx) / (phi * denC)) end
                end)
              (* Ensure SPD via eigenvalue floor *)
              val {values, vectors} = L.eigh {uplo = L.Lower} (T.fromRealVector ([mMax, mMax], rawMat))
              val vals = T.toRealVector values
              val minEv = RealVector.foldl Real.min Real.posInf vals
              val spdMat =
                if minEv >= 1.0e~4 then rawMat
                else
                  let
                    val clipped = RealVector.map (fn v => Real.max (1.0e~4, v)) vals
                    val vScaled = T.mul (vectors, T.fromRealVector ([1, mMax], RealVector.map Math.sqrt clipped))
                    val res = T.toRealVector (B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0,
                                                      a = vScaled, b = vectors, beta = 0.0, c = NONE})
                    val dSqrt = RealVector.tabulate (mMax, fn i => Math.sqrt (RealVector.sub (res, i * mMax + i)))
                  in
                    RealVector.tabulate (mMax * mMax, fn idx =>
                      let val i = idx div mMax val j = idx mod mMax
                      in if i = j then 1.0
                         else RealVector.sub (res, idx) / (RealVector.sub (dSqrt, i) * RealVector.sub (dSqrt, j)) end)
                  end
            in
              (NONE, spdMat)
            end

      fun clusterCorrMatrix (cIdx : int, alphaOpt : real option, rFull : RealVector.vector) : RealVector.vector =
        let
          val cl = Vector.sub (clusters, cIdx)
          val m = Vector.length cl
        in
          case corrStruct of
            Indep => RealVector.tabulate (m * m, fn idx => if idx div m = idx mod m then 1.0 else 0.0)
          | Exch =>
              let val a = Option.valOf alphaOpt
              in RealVector.tabulate (m * m, fn idx => if idx div m = idx mod m then 1.0 else a) end
          | Ar1 =>
              let
                val a = Option.valOf alphaOpt
              in
                RealVector.tabulate (m * m, fn idx =>
                  let val j = idx div m val k = idx mod m
                  in
                    if j = k then 1.0
                    else
                      let
                        val diff =
                          case timeOpt of
                            NONE => IntInf.fromInt (Int.abs (j - k))
                          | SOME tv => IntInf.abs (IntInf.- (Int64.toLarge (Vector.sub (tv, Vector.sub (cl, j))),
                                                             Int64.toLarge (Vector.sub (tv, Vector.sub (cl, k)))))
                      in powRealInf (a, diff) end
                  end)
              end
          | Unstruct =>
              let val pos = Vector.sub (clusterPos, cIdx)
              in
                RealVector.tabulate (m * m, fn idx =>
                  let val pj = Vector.sub (pos, idx div m) val pk = Vector.sub (pos, idx mod m)
                  in RealVector.sub (rFull, pj * mMax + pk) end)
              end
        end

      (* Compute Bread B, Score U, and Cluster Score Matrix S_clusters [nClusters, p] *)
      fun evalEstimatingEq (mu : RealVector.vector, dVec : RealVector.vector, vVec : RealVector.vector,
                            alphaOpt : real option, rFull : RealVector.vector)
        : RealVector.vector * RealVector.vector * RealVector.vector =
        let
          val breadArr = RealArray.array (p * p, 0.0)
          val scoreArr = RealArray.array (p, 0.0)
          val meatArr = RealArray.array (p * p, 0.0)
          fun clLoop cIdx =
            if cIdx >= nClusters then ()
            else
              let
                val cl = Vector.sub (clusters, cIdx)
                val mOrig = Vector.length cl
                val actIdx =
                  let
                    fun collect (j, acc) =
                      if j >= mOrig then Vector.fromList (List.rev acc)
                      else if rowWeight (Vector.sub (cl, j)) > 0.0 then collect (j + 1, j :: acc)
                      else collect (j + 1, acc)
                  in collect (0, []) end
                val m = Vector.length actIdx
              in
                if m = 0 then clLoop (cIdx + 1)
                else
                  let
                    val rFullCl = clusterCorrMatrix (cIdx, alphaOpt, rFull)
                    val rMat =
                      if m = mOrig then rFullCl
                      else RealVector.tabulate (m * m, fn idx =>
                        let val aj = Vector.sub (actIdx, idx div m) val ak = Vector.sub (actIdx, idx mod m)
                        in RealVector.sub (rFullCl, aj * mOrig + ak) end)
                    val actRows = Vector.tabulate (m, fn j => Vector.sub (cl, Vector.sub (actIdx, j)))
                    val aSqrt = RealVector.tabulate (m, fn j => Math.sqrt (RealVector.sub (vVec, Vector.sub (actRows, j))))
                    (* V_i = diag(aSqrt) * R_i * diag(aSqrt) *)
                    val vMat = RealVector.tabulate (m * m, fn idx =>
                      let val j = idx div m val k = idx mod m
                      in RealVector.sub (aSqrt, j) * RealVector.sub (rMat, idx) * RealVector.sub (aSqrt, k) end)
                    (* D_i in [m, p], resid_i in [m] *)
                    val dMat = RealVector.tabulate (m * p, fn idx =>
                      let
                        val j = idx div p val c = idx mod p
                        val row = Vector.sub (actRows, j)
                      in RealVector.sub (dVec, row) * RealVector.sub (xv, row * p + c) end)
                    val resVec = RealVector.tabulate (m, fn j =>
                      let
                        val row = Vector.sub (actRows, j)
                        val mi = case trOpt of NONE => 1.0 | SOME tv => RealVector.sub (tv, row)
                      in RealVector.sub (yv, row) - mi * RealVector.sub (mu, row) end)
                    (* Solve V_i * [VinvD | VinvR] = [D_i | resVec] via Cholesky *)
                    val cholV = L.cholesky {uplo = L.Lower} (symMat (m, vMat))
                    val rhs = T.fromRealVector ([m, p + 1], RealVector.tabulate (m * (p + 1), fn idx =>
                      let val j = idx div (p + 1) val c = idx mod (p + 1)
                      in if c < p then RealVector.sub (dMat, j * p + c) else RealVector.sub (resVec, j) end))
                    val solV = T.toRealVector (L.choleskySolve {uplo = L.Lower} (cholV, rhs))
                    (* Extract VinvD [m, p] and VinvR [m] *)
                    val vInvD = RealVector.tabulate (m * p, fn idx =>
                      RealVector.sub (solV, (idx div p) * (p + 1) + (idx mod p)))
                    val vInvR = RealVector.tabulate (m, fn j =>
                      RealVector.sub (solV, j * (p + 1) + p))
                    val bCl = matMulAtB (m, p, p, dMat, vInvD)
                    val sCl = matMulAtB (m, p, 1, dMat, vInvR)
                    fun accB idx =
                      if idx >= p * p then ()
                      else (RealArray.update (breadArr, idx, RealArray.sub (breadArr, idx) + RealVector.sub (bCl, idx));
                            accB (idx + 1))
                    fun accS c =
                      if c >= p then ()
                      else
                        let
                          val sc = RealVector.sub (sCl, c)
                          val () = RealArray.update (scoreArr, c, RealArray.sub (scoreArr, c) + sc)
                          fun accM c2 =
                            if c2 >= p then ()
                            else (RealArray.update (meatArr, c * p + c2,
                                    RealArray.sub (meatArr, c * p + c2) + sc * RealVector.sub (sCl, c2));
                                  accM (c2 + 1))
                        in accM 0; accS (c + 1) end
                  in
                    accB 0;
                    accS 0;
                    clLoop (cIdx + 1)
                  end
              end
          val () = clLoop 0
        in
          (RealArray.vector breadArr, RealArray.vector scoreArr, RealArray.vector meatArr)
        end

      fun geeLoop (beta : RealVector.vector, iter : int, rPrevOpt : RealVector.vector option,
                   prevStepNorm : real, damp : real) =
        let
          val (mu, dVec, vVec, rVec, phi) =
            case evalMeanAndResid beta of
              SOME res => res
            | NONE => StatsError.fail (StatsError.ConvergenceFailure, "GEE mean exited valid domain")
          val (alphaOpt, rFullRaw) = estimateWorkingCorr (rVec, phi)
          val rFull =
            case rPrevOpt of
              NONE => rFullRaw
            | SOME rPrev =>
                if Real.>= (damp, 1.0) then rFullRaw
                else RealVector.tabulate (mMax * mMax, fn idx =>
                  (1.0 - damp) * RealVector.sub (rPrev, idx) + damp * RealVector.sub (rFullRaw, idx))
          val (bread, score, meat) = evalEstimatingEq (mu, dVec, vVec, alphaOpt, rFull)
          val step = solveSymSpdDamped (p, bread, score)
          val stepNorm = normInfRV step
          val relTol = tol * Real.max (1.0, normInfRV beta)
          val dampNext =
            if iter >= 3 andalso stepNorm >= 0.85 * prevStepNorm then Real.max (0.15, 0.5 * damp)
            else if iter >= 1 andalso stepNorm < 0.5 * prevStepNorm then Real.min (1.0, 1.25 * damp)
            else damp
          fun tryStep (stepScale : real, tries : int) =
            if tries >= 20 then (beta, false)
            else
              let
                val bCand = RealVector.tabulate (p, fn j =>
                  RealVector.sub (beta, j) + stepScale * dampNext * RealVector.sub (step, j))
              in
                case evalMeanAndResid bCand of
                  SOME _ => (bCand, true)
                | NONE => tryStep (0.5 * stepScale, tries + 1)
              end
          val (bNext, ok) = tryStep (1.0, 0)
        in
          if not ok orelse stepNorm <= relTol orelse iter + 1 >= maxIter then
            let
              val (muF, dF, vF, rF, phiF) = Option.valOf (evalMeanAndResid bNext)
              val (alphaF, rFullF) = estimateWorkingCorr (rF, phiF)
              val (breadF, _, meatF) = evalEstimatingEq (muF, dF, vF, alphaF, rFullF)
              val bInv = choleskyInvSym (p, breadF)
              val naiveCov = RealVector.map (fn v => phiF * v) bInv
              val bm = matMulVec (p, p, p, bInv, meatF)
              val robRaw = matMulVec (p, p, p, bm, bInv)
              val robustCov = RealVector.tabulate (p * p, fn idx =>
                let val i = idx div p val j = idx mod p
                in 0.5 * (RealVector.sub (robRaw, i * p + j) + RealVector.sub (robRaw, j * p + i)) end)

              (* Pan (2001) QIC *)
              val qScale = if familyHasEstimatedPhi family then phiF else 1.0
              val qLik =
                let
                  fun lp (i, acc) =
                    if i >= n then acc
                    else
                      let
                        val wi = case wOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
                        val mi = case trOpt of NONE => 1.0 | SOME tv => RealVector.sub (tv, i)
                      in lp (i + 1, acc + (wi / qScale) * unitQuasiLik (family, RealVector.sub (yv, i), RealVector.sub (muF, i), mi)) end
                in lp (0, 0.0) end
              (* Independence information Omega_I = (1/qScale) * sum_i D_i^T A_i^{-1} D_i *)
              val omegaI =
                let
                  val arr = RealArray.array (p * p, 0.0)
                  fun obs i =
                    if i >= n then ()
                    else if rowWeight i <= 0.0 then obs (i + 1)
                    else
                      let
                        val wt = (RealVector.sub (dF, i) * RealVector.sub (dF, i)) / (qScale * RealVector.sub (vF, i))
                        val xOff = i * p
                        fun rLp r =
                          if r >= p then ()
                          else
                            let
                              val wxr = wt * RealVector.sub (xv, xOff + r)
                              fun cLp c =
                                if c >= p then ()
                                else (RealArray.update (arr, r * p + c,
                                        RealArray.sub (arr, r * p + c) + wxr * RealVector.sub (xv, xOff + c));
                                      cLp (c + 1))
                            in cLp 0; rLp (r + 1) end
                      in rLp 0; obs (i + 1) end
                  val () = obs 0
                in RealArray.vector arr end
              val traceTerm =
                let
                  fun tr (i, acc) =
                    if i >= p then acc
                    else
                      let
                        fun inner (j, s) =
                          if j >= p then s
                          else inner (j + 1, s + RealVector.sub (omegaI, i * p + j) * RealVector.sub (robustCov, j * p + i))
                      in tr (i + 1, inner (0, acc)) end
                in tr (0, 0.0) end
              val qicV = ~2.0 * qLik + 2.0 * traceTerm
              val qicuV = ~2.0 * qLik + 2.0 * Real.fromInt p
              val conv = ok andalso stepNorm <= relTol
            in
              (bNext, naiveCov, robustCov, rFullF, phiF, alphaF, qicV, qicuV, qLik, traceTerm, iter + 1, conv)
            end
          else
            geeLoop (bNext, iter + 1, SOME rFull, stepNorm, dampNext)
        end

      val (betaHat, naiveCov, robustCov, rFull, scaleHat, alphaCorr,
           qicV, qicuV, qLik, traceTerm, iters, conv) = geeLoop (beta0, 0, NONE, Real.posInf, 1.0)
    in
      {
        n = n,
        p = p,
        nClusters = nClusters,
        minClusterSize = minCl,
        maxClusterSize = maxCl,
        mMax = mMax,
        family = family,
        link = link,
        corrStruct = corrStruct,
        alpha = alpha,
        featureNames = fNames,
        beta = betaHat,
        naiveCov = naiveCov,
        robustCov = robustCov,
        workingCorr = rFull,
        scale = scaleHat,
        alphaCorr = alphaCorr,
        qicVal = qicV,
        qicuVal = qicuV,
        quasiLikVal = qLik,
        traceTermVal = traceTerm,
        iterations = iters,
        converged = conv
      }
    end

  fun fitGee spec : gee_fit =
    translateBoundary (fn () => fitGeeInternal spec)

  fun geeCoefTable (fit : gee_fit) : Regression.coef_row vector =
    let
      val p = #p fit
      val crit = Dist.quantile stdNormal (1.0 - 0.5 * (#alpha fit))
    in
      Vector.tabulate (p, fn j =>
        let
          val est = RealVector.sub (#beta fit, j)
          val se = Math.sqrt (Real.max (0.0, RealVector.sub (#robustCov fit, j * p + j)))
          val stat = if se > 0.0 then est / se else 0.0
          val pVal = if se > 0.0 then 2.0 * Dist.sf stdNormal (Real.abs stat) else 1.0
        in
          {
            name = Vector.sub (#featureNames fit, j),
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

  fun geeNaiveCov (fit : gee_fit) : T.f64 = T.fromRealVector ([#p fit, #p fit], #naiveCov fit)
  fun geeRobustCov (fit : gee_fit) : T.f64 = T.fromRealVector ([#p fit, #p fit], #robustCov fit)
  fun geeWorkingCorr (fit : gee_fit) : T.f64 = T.fromRealVector ([#mMax fit, #mMax fit], #workingCorr fit)

  fun qic (fit : gee_fit) =
    {
      qic = #qicVal fit,
      qicu = #qicuVal fit,
      quasiLik = #quasiLikVal fit,
      traceTerm = #traceTermVal fit
    }

  fun geeSummary (fit : gee_fit) =
    {
      n = #n fit,
      nClusters = #nClusters fit,
      minClusterSize = #minClusterSize fit,
      maxClusterSize = #maxClusterSize fit,
      p = #p fit,
      scale = #scale fit,
      alphaCorr = #alphaCorr fit,
      qic = #qicVal fit,
      qicu = #qicuVal fit,
      iterations = #iterations fit,
      converged = #converged fit
    }

  fun predictGee (fit : gee_fit) {xNew, offsetNew, kind} : {value : T.f64, se : T.f64} =
    translateBoundary (fn () =>
      let
        val () =
          if kind <> "response" andalso kind <> "link" then
            StatsError.fail (StatsError.InvalidConfig, "predictGee kind must be \"response\" or \"link\"")
          else ()
        val el = resolveLink (#family fit, #link fit)
        val (mNew, pNew) =
          case T.shape xNew of
            [r, c] => (r, c)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "xNew must be a 2-D [m, p] tensor")
        val () =
          if mNew <= 0 then StatsError.fail (StatsError.EmptyData, "xNew cannot be empty")
          else if pNew <> #p fit then StatsError.fail (StatsError.ShapeMismatch, "xNew column count mismatch")
          else ()
        val xv = T.toRealVector xNew
        val () = checkFiniteVec ("xNew", xv)
        val oOpt = checkOptVec ("offsetNew", mNew, offsetNew)
        val xb = matMulVec (mNew, pNew, 1, xv, #beta fit)
        val eta = RealVector.tabulate (mNew, fn i =>
          RealVector.sub (xb, i) + (case oOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)))
        val seLink = RealVector.tabulate (mNew, fn i =>
          let
            val rowOff = i * pNew
            fun rLp (r, acc) =
              if r >= pNew then Math.sqrt (Real.max (0.0, acc))
              else
                let
                  val xr = RealVector.sub (xv, rowOff + r)
                  fun cLp (c, s) =
                    if c >= pNew then s
                    else cLp (c + 1, s + xr * RealVector.sub (#robustCov fit, r * pNew + c) * RealVector.sub (xv, rowOff + c))
                in rLp (r + 1, cLp (0, acc)) end
          in rLp (0, 0.0) end)
        val outVal = RealVector.tabulate (mNew, fn i =>
          let val e = RealVector.sub (eta, i)
          in
            if kind = "link" then e
            else
              case linkInv (el, e) of
                SOME m => m
              | NONE => StatsError.fail (StatsError.InvalidInput, "inverse link out of domain in predictGee")
          end)
        val outSe = RealVector.tabulate (mNew, fn i =>
          let val seL = RealVector.sub (seLink, i)
          in if kind = "link" then seL else Real.abs (linkDeriv (el, RealVector.sub (eta, i), RealVector.sub (outVal, i))) * seL end)
      in
        {
          value = T.fromRealVector ([mNew], outVal),
          se = T.fromRealVector ([mNew], outSe)
        }
      end)
end
