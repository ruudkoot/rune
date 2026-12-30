(* Non-parametric survival estimators (Kaplan-Meier, Nelson-Aalen, Turnbull EM,
   Aalen-Johansen), log-rank and Gray tests, Cox PH and Fine-Gray models,
   parametric AFT, and shared Gamma frailty models.

   Implements: SURVIVAL *)
structure Survival :> SURVIVAL =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure L = Lapack

  datatype diff_weight =
      LogRank
    | PetoPeto
    | GehanWilcoxon
    | TaroneWare
    | FlemingHarrington of real

  datatype tie_method =
      TieBreslow
    | TieEfron
    | TieExact

  datatype cox_residual =
      Martingale
    | Deviance
    | Score
    | Schoenfeld
    | ScaledSchoenfeld

  datatype zph_transform =
      ZphKm
    | ZphRank
    | ZphIdentity
    | ZphLog

  datatype concordance_method =
      HarrellC
    | UnoC of real option

  datatype aft_dist =
      AftWeibull
    | AftExponential
    | AftLogNormal
    | AftLogLogistic
    | AftGenGamma

  type km_fit = {
    times : Tensor.f64,
    nRisk : Tensor.f64,
    nEvent : Tensor.f64,
    nCensor : Tensor.f64,
    survival : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64,
    median : real option,
    medianCi : real option * real option,
    nTotal : int,
    nEvents : int,
    confLevel : real
  }

  type nelson_aalen_fit = {
    times : Tensor.f64,
    nRisk : Tensor.f64,
    nEvent : Tensor.f64,
    cumHazard : Tensor.f64,
    variance : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64,
    survival : Tensor.f64,
    nTotal : int,
    nEvents : int,
    confLevel : real
  }

  type turnbull_fit = {
    intervals : (real * real) vector,
    mass : Tensor.f64,
    survival : Tensor.f64,
    logLik : real,
    iterations : int,
    converged : bool,
    nTotal : int
  }

  type aalen_johansen_fit = {
    times : Tensor.f64,
    causes : Tensor.i64,
    nRisk : Tensor.f64,
    nEvent : Tensor.f64,
    overallSurvival : Tensor.f64,
    cif : Tensor.f64,
    variance : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64,
    nTotal : int,
    confLevel : real
  }

  type surv_diff_result = {
    weight : diff_weight,
    groupLabels : Tensor.i64,
    n : Tensor.i64,
    observed : Tensor.f64,
    expected : Tensor.f64,
    statistic : real,
    df : int,
    pValue : real,
    zStat : real option
  }

  type gray_test_result = {
    cause : int,
    groupLabels : Tensor.i64,
    scores : Tensor.f64,
    cov : Tensor.f64,
    statistic : real,
    df : int,
    pValue : real
  }

  type zph_row = {
    name : string,
    rho : real,
    chisq : real,
    df : int,
    pValue : real
  }

  type cox_zph_result = {
    rows : zph_row vector,
    global : zph_row,
    eventTimes : Tensor.f64,
    transformedTimes : Tensor.f64,
    scaledSchoenfeld : Tensor.f64
  }

  type concordance_result = {
    cIndex : real,
    se : real,
    concordant : real,
    discordant : real,
    tiedRisk : real,
    tiedTime : real,
    nPairs : real
  }

  type baseline_hazard = {
    strata : Tensor.i64,
    times : Tensor.f64,
    cumHazard : Tensor.f64,
    survival : Tensor.f64
  }

  type cox_fit = {
    n : int,
    p : int,
    nEvents : int,
    rank : int,
    featureNames : string vector,
    beta : RealVector.vector,
    aliased : bool vector,
    cov : RealVector.vector,
    modelCov : RealVector.vector,
    alpha : real,
    logLik : real,
    nullLogLik : real,
    lrtStat : real,
    lrtPValue : real,
    scoreStat : real,
    scorePValue : real,
    waldStat : real,
    waldPValue : real,
    concordanceVal : real,
    concordanceSeVal : real,
    scoreNorm : real,
    iterations : int,
    converged : bool,
    tieMethod : tie_method,
    ridge : real,
    time : RealVector.vector,
    startTime : RealVector.vector option,
    event : int vector,
    strata : int vector,
    offset : RealVector.vector,
    weights : RealVector.vector,
    xRaw : RealVector.vector,
    xMeans : RealVector.vector,
    lp : RealVector.vector,
    martingale : RealVector.vector,
    deviance : RealVector.vector,
    scoreRes : RealVector.vector,
    schoenfeld : RealVector.vector,
    scaledSchoenfeld : RealVector.vector,
    eventTimes : RealVector.vector,
    eventStrata : int vector,
    eventWeights : RealVector.vector,
    infoMatsAtEvents : RealVector.vector,
    baseStrata : int vector,
    baseTimes : RealVector.vector,
    baseCumHaz : RealVector.vector
  }

  type fine_gray_fit = {
    n : int,
    p : int,
    nEventsCause : int,
    nEventsCompeting : int,
    nCensored : int,
    cause : int,
    featureNames : string vector,
    beta : RealVector.vector,
    aliased : bool vector,
    cov : RealVector.vector,
    alpha : real,
    logLik : real,
    nullLogLik : real,
    waldStat : real,
    waldPValue : real,
    scoreNorm : real,
    iterations : int,
    converged : bool
  }

  type aft_fit = {
    dist : aft_dist,
    n : int,
    p : int,
    nEvents : int,
    featureNames : string vector,
    beta : RealVector.vector,
    scale : real,
    shape : real option,
    cov : RealVector.vector,
    alpha : real,
    logLik : real,
    nullLogLik : real,
    lrtStat : real,
    lrtPValue : real,
    aic : real,
    bic : real,
    scoreNorm : real,
    iterations : int,
    converged : bool
  }

  type frailty_fit = {
    n : int,
    p : int,
    nEvents : int,
    nClusters : int,
    featureNames : string vector,
    beta : RealVector.vector,
    cov : RealVector.vector,
    alpha : real,
    theta : real,
    thetaSe : real,
    logLik : real,
    marginalLogLik : real,
    lrtFrailtyStat : real,
    lrtFrailtyPValue : real,
    dfEff : real,
    iterations : int,
    converged : bool,
    clusterLabels : Int64.int vector,
    frailties : RealVector.vector,
    logFrailties : RealVector.vector
  }

  val lim = StatsLimits.default
  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}
  val ln2Pi = Math.ln (2.0 * Math.pi)
  val invSqrt2Pi = 1.0 / Math.sqrt (2.0 * Math.pi)

  val translateBoundary = StatsInternal.translateBoundary

  (* ---- Validation & Common Helpers ---- *)

  fun checkFiniteReal (name : string, x : real) : unit =
    if not (Real.isFinite x) then
      StatsError.fail (StatsError.NonFiniteInput, name ^ " must be finite")
    else ()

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

  fun checkConfLevel (cl : real) : unit =
    if not (Real.isFinite cl) orelse cl <= 0.0 orelse cl >= 1.0 then
      StatsError.fail (StatsError.InvalidConfig, "confLevel must lie in (0, 1)")
    else ()

  fun checkAlpha (a : real) : unit =
    if not (Real.isFinite a) orelse a <= 0.0 orelse a >= 1.0 then
      StatsError.fail (StatsError.InvalidConfig, "alpha must lie in (0, 1)")
    else ()

  fun checkF64Vec1D (name : string, expectedN : int option, t : T.f64) : int * RealVector.vector =
    case T.shape t of
      [n] =>
        let
          val () =
            if n <= 0 then
              StatsError.fail (StatsError.EmptyData, name ^ " must be non-empty")
            else if n > #maxSamples lim then
              StatsError.fail (StatsError.LimitExceeded, name ^ " exceeds maxSamples limit")
            else
              case expectedN of
                SOME en =>
                  if n <> en then
                    StatsError.fail (StatsError.ShapeMismatch, name ^ " length does not match sample count")
                  else ()
              | NONE => ()
          val v = T.toRealVector t
          val () = checkFiniteVec (name, v)
        in
          (n, v)
        end
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ " must be a 1-D [n] tensor")

  fun checkI64Vec1D (name : string, expectedN : int, t : T.i64) : Int64.int vector =
    case T.shape t of
      [n] =>
        if n <> expectedN then
          StatsError.fail (StatsError.ShapeMismatch, name ^ " length does not match sample count")
        else T.toVector t
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ " must be a 1-D [n] i64 tensor")

  fun checkBinaryEvent (name : string, expectedN : int, t : T.i64) : int vector =
    let
      val v = checkI64Vec1D (name, expectedN, t)
    in
      Vector.tabulate (expectedN, fn i =>
        let val e = Int64.toInt (Vector.sub (v, i))
        in
          if e <> 0 andalso e <> 1 then
            StatsError.fail (StatsError.InvalidInput, name ^ " entries must be 0 or 1")
          else e
        end)
    end

  fun checkCompEvent (name : string, expectedN : int, t : T.i64) : int vector =
    let
      val v = checkI64Vec1D (name, expectedN, t)
    in
      Vector.tabulate (expectedN, fn i =>
        let val e = Int64.toInt (Vector.sub (v, i))
        in
          if e < 0 then
            StatsError.fail (StatsError.InvalidInput, name ^ " entries must be >= 0")
          else e
        end)
    end

  fun checkWeights (n : int, wOpt : T.f64 option) : RealVector.vector =
    case wOpt of
      NONE => RealVector.tabulate (n, fn _ => 1.0)
    | SOME wt =>
        let
          val (_, wv) = checkF64Vec1D ("weights", SOME n, wt)
          fun loop i =
            if i >= n then ()
            else if RealVector.sub (wv, i) < 0.0 then
              StatsError.fail (StatsError.InvalidInput, "weights must be non-negative")
            else loop (i + 1)
          val () = loop 0
        in
          wv
        end

  fun checkDesign (x : T.f64, expectedN : int, featOpt : string vector option)
    : int * RealVector.vector * string vector =
    case T.shape x of
      [n, p] =>
        let
          val () =
            if n <> expectedN then
              StatsError.fail (StatsError.ShapeMismatch, "x row count does not match sample count")
            else if p <= 0 then
              StatsError.fail (StatsError.EmptyData, "x must have at least 1 feature column")
            else if p > #maxFeatures lim then
              StatsError.fail (StatsError.LimitExceeded, "x column count exceeds maxFeatures limit")
            else ()
          val xv = T.toRealVector x
          val () = checkFiniteVec ("x", xv)
          val fNames =
            case featOpt of
              NONE => Vector.tabulate (p, fn j => "x" ^ Int.toString j)
            | SOME fnms =>
                if Vector.length fnms <> p then
                  StatsError.fail (StatsError.ShapeMismatch, "featureNames length must match number of columns p")
                else fnms
        in
          (p, xv, fNames)
        end
    | _ => StatsError.fail (StatsError.ShapeMismatch, "x must be a 2-D [n, p] tensor")

  fun checkMaxIterAndTol (maxIter : int, tol : real) : unit =
    if maxIter <= 0 then
      StatsError.fail (StatsError.InvalidConfig, "maxIter must be > 0")
    else if maxIter > #maxIter lim then
      StatsError.fail (StatsError.LimitExceeded, "maxIter exceeds maxIter limit")
    else if not (Real.isFinite tol) orelse tol <= 0.0 then
      StatsError.fail (StatsError.InvalidConfig, "tol must be finite and > 0")
    else ()

  fun chiSqUpperP (stat : real, df : int) : real =
    if df <= 0 orelse not (Real.isFinite stat) then 1.0
    else if stat <= 0.0 then 1.0
    else
      let val p = Dist.sf (Dist.ChiSquare {df = Real.fromInt df}) stat
      in if p < 0.0 then 0.0 else if p > 1.0 then 1.0 else p end

  fun normTwoSidedP (z : real) : real =
    if not (Real.isFinite z) then 1.0
    else
      let val p = 2.0 * Dist.sf stdNormal (Real.abs z)
      in if p < 0.0 then 0.0 else if p > 1.0 then 1.0 else p end

  (* Tail-recursive O(n log n) merge sort for lists *)
  fun mergeSort (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun merge ([], ys, acc) = List.revAppend (acc, ys)
        | merge (xs, [], acc) = List.revAppend (acc, xs)
        | merge (x :: xs', y :: ys', acc) =
            case cmp (x, y) of
              GREATER => merge (x :: xs', ys', y :: acc)
            | _ => merge (xs', y :: ys', x :: acc)
      fun step ([], acc) = List.rev acc
        | step ([a], acc) = List.rev (a :: acc)
        | step (a :: b :: rest, acc) = step (rest, merge (a, b, []) :: acc)
      fun loop [] = []
        | loop [one] = one
        | loop lists = loop (step (lists, []))
    in
      loop (List.map (fn x => [x]) xs)
    end

  fun sortIndices (n : int) (cmp : int * int -> order) : int vector =
    let
      val sorted = mergeSort cmp (List.tabulate (n, fn i => i))
    in
      Vector.fromList sorted
    end

  (* Map arbitrary Int64 labels to dense 0..K-1 indices, returning sorted unique labels and index per row *)
  fun factorizeI64 (v : Int64.int vector) : Int64.int vector * int vector =
    let
      val n = Vector.length v
      val orderIdx = sortIndices n (fn (i, j) => Int64.compare (Vector.sub (v, i), Vector.sub (v, j)))
      val idxArr = Array.array (n, 0)
      fun scan (pos, k, prevOpt, labelsRev) =
        if pos >= n then Vector.fromList (List.rev labelsRev)
        else
          let
            val orig = Vector.sub (orderIdx, pos)
            val lbl = Vector.sub (v, orig)
          in
            case prevOpt of
              NONE =>
                (Array.update (idxArr, orig, 0);
                 scan (pos + 1, 1, SOME lbl, [lbl]))
            | SOME p =>
                if lbl = p then
                  (Array.update (idxArr, orig, k - 1);
                   scan (pos + 1, k, prevOpt, labelsRev))
                else
                  (Array.update (idxArr, orig, k);
                   scan (pos + 1, k + 1, SOME lbl, lbl :: labelsRev))
          end
      val labels = scan (0, 0, NONE, [])
      val _ =
        if Vector.length labels > #maxGroups lim then
          StatsError.fail (StatsError.LimitExceeded, "group count exceeds maxGroups limit")
        else ()
    in
      (labels, Array.vector idxArr)
    end

  fun infNormVec (v : RealVector.vector) : real =
    let
      val n = RealVector.length v
      fun loop (i, m) =
        if i >= n then m
        else
          let val a = Real.abs (RealVector.sub (v, i))
          in loop (i + 1, if a > m then a else m) end
    in
      loop (0, 0.0)
    end

  (* Solve symmetric PSD system H x = g with Cholesky + spectral/SVD fallback, returning (x, cov, rank, aliased) *)
  fun solveSymPsdSystem (p : int, hFlat : RealVector.vector, g : RealVector.vector)
    : RealVector.vector * RealVector.vector * int * bool vector =
    let
      val hMat = T.fromRealVector ([p, p], hFlat)
      val gCol = T.fromRealVector ([p, 1], g)
      fun tryChol () =
        let
          val chol = L.cholesky {uplo = L.Lower} hMat
          val sol = L.choleskySolve {uplo = L.Lower} (chol, gCol)
          val inv = L.choleskyInv {uplo = L.Lower} chol
        in
          SOME (T.toRealVector sol, T.toRealVector inv, p, Vector.tabulate (p, fn _ => false))
        end
        handle _ => NONE
    in
      case tryChol () of
        SOME res => res
      | NONE =>
          let
            val sym = T.mul (T.scalar D.f64 0.5, T.add (hMat, T.transpose2d hMat))
            val {values, vectors} = L.eigh {uplo = L.Lower} sym
            val evals = T.toRealVector values
            val evecs = T.toRealVector vectors
            val maxEv =
              let
                fun loop (k, mx) =
                  if k >= p then mx
                  else loop (k + 1, Real.max (mx, RealVector.sub (evals, k)))
              in
                loop (0, 0.0)
              end
            val tolEv = Real.max (1.0e~12, 1.0e~11 * Real.max (1.0, maxEv))
            val rankRef = ref 0
            val invEvals = RealVector.tabulate (p, fn k =>
              let val lam = RealVector.sub (evals, k)
              in
                if lam > tolEv then (rankRef := !rankRef + 1; 1.0 / lam)
                else 0.0
              end)
            (* Compute step = V * diag(invEvals) * V^T * g and cov = V * diag(invEvals) * V^T *)
            val vtG = RealVector.tabulate (p, fn k =>
              let
                fun dot (i, acc) =
                  if i >= p then acc
                  else dot (i + 1, acc + RealVector.sub (evecs, i * p + k) * RealVector.sub (g, i))
              in
                dot (0, 0.0) * RealVector.sub (invEvals, k)
              end)
            val sol = RealVector.tabulate (p, fn i =>
              let
                fun dot (k, acc) =
                  if k >= p then acc
                  else dot (k + 1, acc + RealVector.sub (evecs, i * p + k) * RealVector.sub (vtG, k))
              in
                dot (0, 0.0)
              end)
            val cov = RealVector.tabulate (p * p, fn idx =>
              let
                val i = idx div p
                val j = idx mod p
                fun dot (k, acc) =
                  if k >= p then acc
                  else dot (k + 1, acc + RealVector.sub (evecs, i * p + k) * RealVector.sub (invEvals, k) * RealVector.sub (evecs, j * p + k))
              in
                dot (0, 0.0)
              end)
            val aliased = Vector.tabulate (p, fn i =>
              RealVector.sub (cov, i * p + i) <= 1.0e~15)
          in
            (sol, cov, !rankRef, aliased)
          end
    end

  (* Compute quadratic form u^T H^{-1} u safely using eigendecomposition *)
  fun symQuadForm (p : int, matFlat : RealVector.vector, u : RealVector.vector) : real * int =
    let
      val mat = T.fromRealVector ([p, p], matFlat)
      val sym = T.mul (T.scalar D.f64 0.5, T.add (mat, T.transpose2d mat))
      val {values, vectors} = L.eigh {uplo = L.Lower} sym
      val evals = T.toRealVector values
      val evecs = T.toRealVector vectors
      val maxEv =
        let
          fun loop (k, mx) =
            if k >= p then mx
            else loop (k + 1, Real.max (mx, RealVector.sub (evals, k)))
        in
          loop (0, 0.0)
        end
      val tolEv = Real.max (1.0e~12, 1.0e~11 * Real.max (1.0, maxEv))
      fun loop (k, stat, df) =
        if k >= p then (stat, df)
        else
          let val lam = RealVector.sub (evals, k)
          in
            if lam > tolEv then
              let
                fun dot (i, acc) =
                  if i >= p then acc
                  else dot (i + 1, acc + RealVector.sub (evecs, i * p + k) * RealVector.sub (u, i))
                val c = dot (0, 0.0)
              in
                loop (k + 1, stat + (c * c) / lam, df + 1)
              end
            else loop (k + 1, stat, df)
          end
    in
      loop (0, 0.0, 0)
    end

  fun buildCoefTable (
    p : int,
    fNames : string vector,
    beta : RealVector.vector,
    cov : RealVector.vector,
    aliased : bool vector,
    alpha : real
  ) : Regression.coef_row vector =
    let
      val zCrit = Dist.quantile stdNormal (1.0 - 0.5 * alpha)
    in
      Vector.tabulate (p, fn j =>
        let
          val isAl = Vector.sub (aliased, j)
          val est = if isAl then 0.0 else RealVector.sub (beta, j)
          val vjj = Real.max (0.0, RealVector.sub (cov, j * p + j))
          val se = if isAl then 0.0 else Math.sqrt vjj
          val stat =
            if isAl orelse se <= 0.0 then 0.0
            else est / se
          val pv =
            if isAl orelse se <= 0.0 then 1.0
            else normTwoSidedP stat
          val ciLo = if isAl then 0.0 else est - zCrit * se
          val ciHi = if isAl then 0.0 else est + zCrit * se
        in
          {
            name = Vector.sub (fNames, j),
            estimate = est,
            se = se,
            stat = stat,
            pValue = pv,
            ciLo = ciLo,
            ciHi = ciHi,
            aliased = isAl
          }
        end)
    end

  (* ---- Non-Parametric Risk-Set Grouping ---- *)

  fun computeAtRiskTable (
    n : int,
    time : RealVector.vector,
    entryOpt : RealVector.vector option,
    weights : RealVector.vector
  ) : {uniqueTimes : real list, timeToIdx : real -> int, nRiskAtTime : real list} =
    (* Helper used below via direct sweep *)
    {uniqueTimes = [], timeToIdx = fn _ => 0, nRiskAtTime = []}

  (* Compute median or CI crossing time matching R survival::survfit convention *)
  fun findSurvivalCrossing (times : RealVector.vector, vals : RealVector.vector, target : real) : real option =
    let
      val m = RealVector.length times
      fun findFirst i =
        if i >= m then NONE
        else
          let val s = RealVector.sub (vals, i)
          in
            if s < target - 1.0e~12 then SOME (RealVector.sub (times, i))
            else if Real.abs (s - target) <= 1.0e~12 then
              let
                fun findStrictBelow k =
                  if k >= m then SOME (RealVector.sub (times, i))
                  else if RealVector.sub (vals, k) < target - 1.0e~12 then
                    SOME (0.5 * (RealVector.sub (times, i) + RealVector.sub (times, k)))
                  else findStrictBelow (k + 1)
              in
                findStrictBelow (i + 1)
              end
            else findFirst (i + 1)
          end
    in
      findFirst 0
    end

  (* ---- 1. Kaplan-Meier, RMST & Nelson-Aalen ---- *)

  fun kmAndNaCore (
    timeT : T.f64,
    eventT : T.i64,
    entryOpt : T.f64 option,
    weightsOpt : T.f64 option,
    confLevel : real
  ) =
    let
      val () = checkConfLevel confLevel
      val (n, tv) = checkF64Vec1D ("time", NONE, timeT)
      val ev = checkBinaryEvent ("event", n, eventT)
      val wv = checkWeights (n, weightsOpt)
      val entryVec =
        case entryOpt of
          NONE => NONE
        | SOME et =>
            let
              val (_, ent) = checkF64Vec1D ("entry", SOME n, et)
              fun chk i =
                if i >= n then ()
                else if RealVector.sub (ent, i) >= RealVector.sub (tv, i) then
                  StatsError.fail (StatsError.InvalidInput, "entry must be strictly less than time")
                else chk (i + 1)
              val () = chk 0
            in
              SOME ent
            end
      val exitOrder = sortIndices n (fn (i, j) => Real.compare (RealVector.sub (tv, i), RealVector.sub (tv, j)))
      val entryOrder =
        case entryVec of
          NONE => NONE
        | SOME ent => SOME (sortIndices n (fn (i, j) => Real.compare (RealVector.sub (ent, i), RealVector.sub (ent, j))))
      val initRisk =
        case entryVec of
          NONE =>
            let
              fun sumW (i, acc) =
                if i >= n then acc else sumW (i + 1, acc + RealVector.sub (wv, i))
            in
              sumW (0, 0.0)
            end
        | SOME _ => 0.0
      val zCrit = Dist.quantile stdNormal (0.5 + 0.5 * confLevel)

      (* Sweep unique exit times *)
      fun sweep (posExit, posEntry, curRisk, sVal, gwSum, naH, naVar, nEvTot,
                 tAcc, rAcc, dAcc, cAcc, sAcc, seAcc, loAcc, hiAcc,
                 naHAcc, naVAcc, naSeAcc, naLoAcc, naHiAcc, naSAcc) =
        if posExit >= n then
          {
            times = List.rev tAcc,
            nRisk = List.rev rAcc,
            nEvent = List.rev dAcc,
            nCensor = List.rev cAcc,
            survival = List.rev sAcc,
            se = List.rev seAcc,
            ciLo = List.rev loAcc,
            ciHi = List.rev hiAcc,
            naH = List.rev naHAcc,
            naVar = List.rev naVAcc,
            naSe = List.rev naSeAcc,
            naLo = List.rev naLoAcc,
            naHi = List.rev naHiAcc,
            naS = List.rev naSAcc,
            nEvents = nEvTot
          }
        else
          let
            val tCur = RealVector.sub (tv, Vector.sub (exitOrder, posExit))
            (* Add any subjects with entry < tCur *)
            val (posEntry', riskAfterEntry) =
              case (entryVec, entryOrder) of
                (SOME ent, SOME eOrd) =>
                  let
                    fun addEnt (pe, r) =
                      if pe >= n then (pe, r)
                      else
                        let val idx = Vector.sub (eOrd, pe)
                        in
                          if RealVector.sub (ent, idx) < tCur then
                            addEnt (pe + 1, r + RealVector.sub (wv, idx))
                          else (pe, r)
                        end
                  in
                    addEnt (posEntry, curRisk)
                  end
              | _ => (posEntry, curRisk)
            (* Consume all subjects exiting at tCur *)
            fun consume (pe, dW, cW, dCnt) =
              if pe >= n then (pe, dW, cW, dCnt)
              else
                let val idx = Vector.sub (exitOrder, pe)
                in
                  if Real.== (RealVector.sub (tv, idx), tCur) then
                    let val w = RealVector.sub (wv, idx)
                    in
                      if Vector.sub (ev, idx) = 1 then
                        consume (pe + 1, dW + w, cW, dCnt + 1)
                      else
                        consume (pe + 1, dW, cW + w, dCnt)
                    end
                  else (pe, dW, cW, dCnt)
                end
            val (posExit', dW, cW, dCnt) = consume (posExit, 0.0, 0.0, 0)
            val y = riskAfterEntry
            val riskAfterExit = Real.max (0.0, riskAfterEntry - dW - cW)
          in
            if y <= 0.0 then
              sweep (posExit', posEntry', riskAfterExit, sVal, gwSum, naH, naVar, nEvTot + dCnt,
                     tAcc, rAcc, dAcc, cAcc, sAcc, seAcc, loAcc, hiAcc,
                     naHAcc, naVAcc, naSeAcc, naLoAcc, naHiAcc, naSAcc)
            else
              let
                val sNew =
                  if dW <= 0.0 then sVal
                  else if dW >= y then 0.0
                  else sVal * (1.0 - dW / y)
                val gwSumNew =
                  if dW <= 0.0 orelse y <= dW then gwSum
                  else gwSum + dW / (y * (y - dW))
                val seNew =
                  if sNew <= 0.0 then 0.0
                  else sNew * Math.sqrt gwSumNew
                val (ciLo, ciHi) =
                  if sNew >= 1.0 then (1.0, 1.0)
                  else if sNew <= 0.0 then (0.0, 0.0)
                  else if gwSumNew <= 0.0 then (sNew, sNew)
                  else
                    let
                      val absLnS = Real.abs (Math.ln sNew)
                    in
                      if absLnS <= 1.0e~300 then (0.0, 1.0)
                      else
                        let
                          val seLog = Math.sqrt gwSumNew
                          val arg = zCrit * (seLog / absLnS)
                          val lo = if arg > 700.0 then 0.0 else Math.pow (sNew, Math.exp arg)
                          val hi = if arg > 700.0 then 1.0 else Math.pow (sNew, Math.exp (~arg))
                        in
                          (Real.max (0.0, Real.min (1.0, lo)), Real.max (0.0, Real.min (1.0, hi)))
                        end
                    end
                val naHNew = if dW > 0.0 then naH + dW / y else naH
                val naVarNew = if dW > 0.0 then naVar + dW / (y * y) else naVar
                val naSeNew = Math.sqrt naVarNew
                val (naLo, naHi) =
                  if naHNew <= 0.0 then (0.0, 0.0)
                  else
                    let
                      val rel = zCrit * naSeNew / naHNew
                      val lnNaH = Math.ln naHNew
                      val lo' = if lnNaH - rel < ~709.0 then 0.0 else Math.exp (lnNaH - rel)
                      val hi' = if lnNaH + rel > 709.0 then Real.posInf else Math.exp (lnNaH + rel)
                    in (lo', hi') end
                val naSNew = Math.exp (~naHNew)
              in
                sweep (posExit', posEntry', riskAfterExit, sNew, gwSumNew, naHNew, naVarNew, nEvTot + dCnt,
                       tCur :: tAcc, y :: rAcc, dW :: dAcc, cW :: cAcc, sNew :: sAcc,
                       seNew :: seAcc, ciLo :: loAcc, ciHi :: hiAcc,
                       naHNew :: naHAcc, naVarNew :: naVAcc, naSeNew :: naSeAcc,
                       naLo :: naLoAcc, naHi :: naHiAcc, naSNew :: naSAcc)
              end
          end

      val res = sweep (0, 0, initRisk, 1.0, 0.0, 0.0, 0.0, 0,
                       [], [], [], [], [], [], [], [],
                       [], [], [], [], [], [])
      val m = List.length (#times res)
      val timesV = RealVector.fromList (#times res)
      val survV = RealVector.fromList (#survival res)
      val ciLoV = RealVector.fromList (#ciLo res)
      val ciHiV = RealVector.fromList (#ciHi res)
      val med = findSurvivalCrossing (timesV, survV, 0.5)
      val medLo = findSurvivalCrossing (timesV, ciLoV, 0.5)
      val medHi = findSurvivalCrossing (timesV, ciHiV, 0.5)
    in
      {
        nTotal = n,
        m = m,
        times = timesV,
        nRisk = RealVector.fromList (#nRisk res),
        nEvent = RealVector.fromList (#nEvent res),
        nCensor = RealVector.fromList (#nCensor res),
        survival = survV,
        se = RealVector.fromList (#se res),
        ciLo = ciLoV,
        ciHi = ciHiV,
        median = med,
        medianCi = (medLo, medHi),
        naH = RealVector.fromList (#naH res),
        naVar = RealVector.fromList (#naVar res),
        naSe = RealVector.fromList (#naSe res),
        naLo = RealVector.fromList (#naLo res),
        naHi = RealVector.fromList (#naHi res),
        naS = RealVector.fromList (#naS res),
        nEvents = #nEvents res
      }
    end

  fun kaplanMeier {time, event, entry, weights, confLevel} : km_fit =
    translateBoundary (fn () =>
      let
        val c = kmAndNaCore (time, event, entry, weights, confLevel)
        val m = #m c
      in
        {
          times = T.fromRealVector ([m], #times c),
          nRisk = T.fromRealVector ([m], #nRisk c),
          nEvent = T.fromRealVector ([m], #nEvent c),
          nCensor = T.fromRealVector ([m], #nCensor c),
          survival = T.fromRealVector ([m], #survival c),
          se = T.fromRealVector ([m], #se c),
          ciLo = T.fromRealVector ([m], #ciLo c),
          ciHi = T.fromRealVector ([m], #ciHi c),
          median = #median c,
          medianCi = #medianCi c,
          nTotal = #nTotal c,
          nEvents = #nEvents c,
          confLevel = confLevel
        }
      end)

  fun rmst {tau} (km : km_fit) : {rmst : real, se : real, ciLo : real, ciHi : real} =
    translateBoundary (fn () =>
      let
        val () = checkFiniteReal ("tau", tau)
        val () =
          if tau <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "tau must be > 0")
          else ()
        val tv = T.toRealVector (#times km)
        val sv = T.toRealVector (#survival km)
        val rv = T.toRealVector (#nRisk km)
        val dv = T.toRealVector (#nEvent km)
        val m = RealVector.length tv
        val prefixArea = RealArray.array (m, 0.0)
        fun areaLoop (j, tPrev, sPrev, accArea) =
          if j >= m then
            accArea + (if tPrev < tau then sPrev * (tau - tPrev) else 0.0)
          else
            let
              val tj = RealVector.sub (tv, j)
            in
              if tj <= 0.0 then
                (RealArray.update (prefixArea, j, 0.0);
                 areaLoop (j + 1, 0.0, RealVector.sub (sv, j), 0.0))
              else if tj >= tau then
                accArea + sPrev * (tau - tPrev)
              else
                let
                  val newArea = accArea + sPrev * (tj - tPrev)
                  val () = RealArray.update (prefixArea, j, newArea)
                in
                  areaLoop (j + 1, tj, RealVector.sub (sv, j), newArea)
                end
            end
        val rmstVal = areaLoop (0, 0.0, 1.0, 0.0)
        fun varLoop (j, accVar) =
          if j >= m then accVar
          else
            let val tj = RealVector.sub (tv, j)
            in
              if tj >= tau then accVar
              else
                let
                  val dj = RealVector.sub (dv, j)
                  val yj = RealVector.sub (rv, j)
                in
                  if dj <= 0.0 orelse yj <= dj then
                    varLoop (j + 1, accVar)
                  else
                    let
                      val remArea = rmstVal - RealArray.sub (prefixArea, j)
                      val term = (dj / (yj * (yj - dj))) * remArea * remArea
                    in
                      varLoop (j + 1, accVar + term)
                    end
                end
            end
        val se = Math.sqrt (Real.max (0.0, varLoop (0, 0.0)))
        val zCrit = Dist.quantile stdNormal (0.5 + 0.5 * (#confLevel km))
        val lo = Real.max (0.0, rmstVal - zCrit * se)
        val hi = Real.min (tau, rmstVal + zCrit * se)
      in
        {rmst = rmstVal, se = se, ciLo = lo, ciHi = hi}
      end)

  fun nelsonAalen {time, event, entry, weights, confLevel} : nelson_aalen_fit =
    translateBoundary (fn () =>
      let
        val c = kmAndNaCore (time, event, entry, weights, confLevel)
        val m = #m c
      in
        {
          times = T.fromRealVector ([m], #times c),
          nRisk = T.fromRealVector ([m], #nRisk c),
          nEvent = T.fromRealVector ([m], #nEvent c),
          cumHazard = T.fromRealVector ([m], #naH c),
          variance = T.fromRealVector ([m], #naVar c),
          se = T.fromRealVector ([m], #naSe c),
          ciLo = T.fromRealVector ([m], #naLo c),
          ciHi = T.fromRealVector ([m], #naHi c),
          survival = T.fromRealVector ([m], #naS c),
          nTotal = #nTotal c,
          nEvents = #nEvents c,
          confLevel = confLevel
        }
      end)

  (* ---- 2. Turnbull Self-Consistent EM (Interval Censoring) ---- *)

  fun turnbullEm {left, right, maxIter, tol} : turnbull_fit =
    translateBoundary (fn () =>
      let
        val () = checkMaxIterAndTol (maxIter, tol)
        val (n, lv) = checkF64Vec1D ("left", NONE, left)
        val rv =
          case T.shape right of
            [nr] =>
              if nr <> n then
                StatsError.fail (StatsError.ShapeMismatch, "right length must match left length")
              else T.toRealVector right
          | _ => StatsError.fail (StatsError.ShapeMismatch, "right must be a 1-D [n] tensor")
        val () =
          let
            fun chk i =
              if i >= n then ()
              else
                let
                  val l = RealVector.sub (lv, i)
                  val r = RealVector.sub (rv, i)
                in
                  if l < 0.0 then
                    StatsError.fail (StatsError.InvalidInput, "left endpoints must be >= 0")
                  else if Real.isNan r orelse Real.== (r, Real.negInf) then
                    StatsError.fail (StatsError.NonFiniteInput, "right contains NaN or -Inf")
                  else if r < l then
                    StatsError.fail (StatsError.InvalidInput, "right endpoint must be >= left endpoint")
                  else chk (i + 1)
                end
          in
            chk 0
          end

        (* Endpoint events: (coord, kind):
           kind 0 = exact left [L, L]
           kind 2 = right endpoint R]
           kind 1 = open left (L
           Priority at equal coord: 0 < 2 < 1 *)
        fun prio k = if k = 0 then 0 else if k = 2 then 1 else 2
        val events =
          let
            fun build (i, acc) =
              if i >= n then acc
              else
                let
                  val l = RealVector.sub (lv, i)
                  val r = RealVector.sub (rv, i)
                in
                  if Real.== (l, r) then
                    build (i + 1, (l, 0) :: (r, 2) :: acc)
                  else
                    build (i + 1, (l, 1) :: (r, 2) :: acc)
                end
            val raw = build (0, [])
          in
            mergeSort (fn ((c1, k1), (c2, k2)) =>
              case Real.compare (c1, c2) of
                EQUAL => Int.compare (prio k1, prio k2)
              | ord => ord) raw
          end

        (* Innermost Turnbull intervals occur at adjacent (left, right) pairs *)
        val intervalsList =
          let
            fun extract ([], _, acc) = List.rev acc
              | extract ((c, k) :: rest, prevOpt, acc) =
                  if k = 0 orelse k = 1 then
                    extract (rest, SOME (c, k), acc)
                  else
                    case prevOpt of
                      SOME (cl, _) =>
                        let
                          val dup =
                            case acc of
                              (aq, ap) :: _ => Real.== (aq, cl) andalso Real.== (ap, c)
                            | [] => false
                        in
                          extract (rest, NONE, if dup then acc else (cl, c) :: acc)
                        end
                    | NONE => extract (rest, NONE, acc)
          in
            extract (events, NONE, [])
          end

        val m = List.length intervalsList
        val () =
          if m = 0 then
            StatsError.fail (StatsError.InvalidInput, "no valid Turnbull intervals found")
          else ()
        val ivVec = Vector.fromList intervalsList

        (* Build sparse observation -> contained Turnbull interval indices *)
        val obsIntervals = Vector.tabulate (n, fn i =>
          let
            val l = RealVector.sub (lv, i)
            val r = RealVector.sub (rv, i)
            val isExact = Real.== (l, r)
            fun collect (j, acc) =
              if j >= m then Vector.fromList (List.rev acc)
              else
                let
                  val (q, p) = Vector.sub (ivVec, j)
                  val inside =
                    if isExact then Real.== (q, l) andalso Real.== (p, l)
                    else if Real.== (q, p) then l < q andalso p <= r
                    else l <= q andalso p <= r
                in
                  collect (j + 1, if inside then j :: acc else acc)
                end
            val js = collect (0, [])
          in
            if Vector.length js = 0 then
              StatsError.fail (StatsError.InvalidInput, "observation contains no Turnbull interval")
            else js
          end)

        val invN = 1.0 / Real.fromInt n

        fun emMap (sVec : RealVector.vector) : RealVector.vector * real * real * bool =
          let
            val gArr = RealArray.array (m, 0.0)
            fun eLoop (i, ll) =
              if i >= n then ll
              else
                let
                  val js = Vector.sub (obsIntervals, i)
                  val k = Vector.length js
                  fun sumMass (u, acc) =
                    if u >= k then acc
                    else sumMass (u + 1, acc + RealVector.sub (sVec, Vector.sub (js, u)))
                  val denom = sumMass (0, 0.0)
                in
                  if denom <= 0.0 then eLoop (i + 1, ll)
                  else
                    let
                      val scale = invN / denom
                      fun upd u =
                        if u >= k then ()
                        else
                          let val j = Vector.sub (js, u)
                          in
                            RealArray.update (gArr, j, RealArray.sub (gArr, j) + scale);
                            upd (u + 1)
                          end
                      val () = upd 0
                    in
                      eLoop (i + 1, ll + Math.ln denom)
                    end
                end
            val ll = eLoop (0, 0.0)
            val sNew = RealVector.tabulate (m, fn j => RealVector.sub (sVec, j) * RealArray.sub (gArr, j))
            fun kktLoop (j, mx, badZero) =
              if j >= m then (mx, badZero)
              else
                let
                  val gj = RealArray.sub (gArr, j)
                  val sj = RealVector.sub (sVec, j)
                  val v1 = gj - 1.0
                  val v2 = sj * Real.abs (gj - 1.0)
                  val bz = badZero orelse (sj <= 0.0 andalso v1 > tol)
                in
                  kktLoop (j + 1, Real.max (mx, Real.max (v1, v2)), bz)
                end
            val (kktMax, hasBadZero) = kktLoop (0, 0.0, false)
          in
            (sNew, ll, kktMax, hasBadZero)
          end

        fun evalLl (sVec : RealVector.vector) : real =
          let
            fun eLoop (i, ll) =
              if i >= n then ll
              else
                let
                  val js = Vector.sub (obsIntervals, i)
                  val k = Vector.length js
                  fun sumMass (u, acc) =
                    if u >= k then acc
                    else sumMass (u + 1, acc + RealVector.sub (sVec, Vector.sub (js, u)))
                  val denom = sumMass (0, 0.0)
                in
                  if denom <= 0.0 then Real.negInf
                  else eLoop (i + 1, ll + Math.ln denom)
                end
          in
            eLoop (0, 0.0)
          end

        fun emLoop (iter, s0) =
          let
            val (s1, ll0, kkt0, _) = emMap s0
          in
            if kkt0 <= tol then
              (s0, ll0, iter - 1, true)
            else if iter > maxIter then
              (s1, evalLl s1, maxIter, false)
            else
              let
                val (s2, ll1, kkt1, _) = emMap s1
              in
                if kkt1 <= tol then
                  (s1, ll1, iter, true)
                else
                  let
                    val r = RealVector.tabulate (m, fn j => RealVector.sub (s1, j) - RealVector.sub (s0, j))
                    val v = RealVector.tabulate (m, fn j => (RealVector.sub (s2, j) - RealVector.sub (s1, j)) - RealVector.sub (r, j))
                    fun norm2 vec =
                      let fun s (j, a) = if j >= m then a else let val x = RealVector.sub (vec, j) in s (j + 1, a + x * x) end
                      in s (0, 0.0) end
                    val rn2 = norm2 r
                    val vn2 = norm2 v
                  in
                    if vn2 <= 1.0e~30 then
                      emLoop (iter + 1, s2)
                    else
                      let
                        val stepA0 = Real.max (~1000.0, Real.min (~1.0, ~(Math.sqrt (rn2 / vn2))))
                        fun trySquarem (tries, stepA) =
                          if tries > 12 orelse stepA >= ~1.0 then
                            emLoop (iter + 1, s2)
                          else
                            let
                              val raw = RealVector.tabulate (m, fn j =>
                                Real.max (0.0, RealVector.sub (s0, j) - 2.0 * stepA * RealVector.sub (r, j) + stepA * stepA * RealVector.sub (v, j)))
                              val sumRaw =
                                let fun s (j, a) = if j >= m then a else s (j + 1, a + RealVector.sub (raw, j))
                                in s (0, 0.0) end
                            in
                              if sumRaw <= 0.0 then
                                trySquarem (tries + 1, 0.5 * (stepA - 1.0))
                              else
                                let
                                  val sProj = RealVector.tabulate (m, fn j => RealVector.sub (raw, j) / sumRaw)
                                  val llProj = evalLl sProj
                                in
                                  if Real.isFinite llProj andalso llProj >= ll1 - 1.0e~14 then
                                    let val (s3, ll3, _, badZero) = emMap sProj
                                    in
                                      if badZero then trySquarem (tries + 1, 0.5 * (stepA - 1.0))
                                      else emLoop (iter + 1, if ll3 >= llProj then s3 else sProj)
                                    end
                                  else
                                    trySquarem (tries + 1, 0.5 * (stepA - 1.0))
                                end
                            end
                      in
                        trySquarem (0, stepA0)
                      end
                  end
              end
          end

        val initS = RealVector.tabulate (m, fn _ => 1.0 / Real.fromInt m)
        val (massVec, ll, iters, conv) = emLoop (1, initS)
        val survArr = RealArray.array (m, 0.0)
        val _ =
          let
            fun cum (j, s) =
              if j >= m then ()
              else
                let val s' = Real.max (0.0, s - RealVector.sub (massVec, j))
                in
                  RealArray.update (survArr, j, s');
                  cum (j + 1, s')
                end
          in
            cum (0, 1.0)
          end
      in
        {
          intervals = ivVec,
          mass = T.fromRealVector ([m], massVec),
          survival = T.fromRealVector ([m], RealArray.vector survArr),
          logLik = ll,
          iterations = iters,
          converged = conv,
          nTotal = n
        }
      end)

  (* ---- 3. Aalen-Johansen Competing Risks CIF ---- *)

  fun aalenJohansen {time, event, entry, weights, confLevel} : aalen_johansen_fit =
    translateBoundary (fn () =>
      let
        val () = checkConfLevel confLevel
        val (n, tv) = checkF64Vec1D ("time", NONE, time)
        val ev = checkCompEvent ("event", n, event)
        val wv = checkWeights (n, weights)
        val entryVec =
          case entry of
            NONE => NONE
          | SOME et =>
              let
                val (_, ent) = checkF64Vec1D ("entry", SOME n, et)
                fun chk i =
                  if i >= n then ()
                  else if RealVector.sub (ent, i) >= RealVector.sub (tv, i) then
                    StatsError.fail (StatsError.InvalidInput, "entry must be strictly less than time")
                  else chk (i + 1)
                val () = chk 0
              in
                SOME ent
              end

        (* Collect distinct positive cause codes sorted ascending *)
        val causesRaw =
          let
            fun collect (i, acc) =
              if i >= n then acc
              else
                let val e = Vector.sub (ev, i)
                in if e > 0 then collect (i + 1, e :: acc) else collect (i + 1, acc) end
            val sorted = mergeSort Int.compare (collect (0, []))
            fun dedup ([], acc) = List.rev acc
              | dedup (x :: xs, []) = dedup (xs, [x])
              | dedup (x :: xs, y :: ys) =
                  if x = y then dedup (xs, y :: ys) else dedup (xs, x :: y :: ys)
          in
            dedup (sorted, [])
          end
        val causesVec = Vector.fromList causesRaw
        val kCauses = Vector.length causesVec
        fun causeToCol (c : int) : int =
          let
            fun find i =
              if i >= kCauses then ~1
              else if Vector.sub (causesVec, i) = c then i
              else find (i + 1)
          in
            find 0
          end

        val exitOrder = sortIndices n (fn (i, j) => Real.compare (RealVector.sub (tv, i), RealVector.sub (tv, j)))
        val entryOrder =
          case entryVec of
            NONE => NONE
          | SOME ent => SOME (sortIndices n (fn (i, j) => Real.compare (RealVector.sub (ent, i), RealVector.sub (ent, j))))
        val initRisk =
          case entryVec of
            NONE =>
              let
                fun sumW (i, acc) = if i >= n then acc else sumW (i + 1, acc + RealVector.sub (wv, i))
              in
                sumW (0, 0.0)
              end
          | SOME _ => 0.0

        (* First pass: collect step statistics (t_j, Y_j, d_{j,0..K-1}, S_{j-1}, S_j, cif_j) *)
        fun sweep (posExit, posEntry, curRisk, sVal, cifPrev, accSteps) =
          if posExit >= n then List.rev accSteps
          else
            let
              val tCur = RealVector.sub (tv, Vector.sub (exitOrder, posExit))
              val (posEntry', riskAfterEntry) =
                case (entryVec, entryOrder) of
                  (SOME ent, SOME eOrd) =>
                    let
                      fun addEnt (pe, r) =
                        if pe >= n then (pe, r)
                        else
                          let val idx = Vector.sub (eOrd, pe)
                          in
                            if RealVector.sub (ent, idx) < tCur then
                              addEnt (pe + 1, r + RealVector.sub (wv, idx))
                            else (pe, r)
                          end
                    in
                      addEnt (posEntry, curRisk)
                    end
                | _ => (posEntry, curRisk)
              val dCause = RealArray.array (kCauses, 0.0)
              fun consume (pe, dTotW, cTotW) =
                if pe >= n then (pe, dTotW, cTotW)
                else
                  let val idx = Vector.sub (exitOrder, pe)
                  in
                    if Real.== (RealVector.sub (tv, idx), tCur) then
                      let
                        val w = RealVector.sub (wv, idx)
                        val e = Vector.sub (ev, idx)
                      in
                        if e > 0 then
                          let val cIdx = causeToCol e
                          in
                            RealArray.update (dCause, cIdx, RealArray.sub (dCause, cIdx) + w);
                            consume (pe + 1, dTotW + w, cTotW)
                          end
                        else
                          consume (pe + 1, dTotW, cTotW + w)
                      end
                    else (pe, dTotW, cTotW)
                  end
              val (posExit', dTotW, cTotW) = consume (posExit, 0.0, 0.0)
              val y = riskAfterEntry
              val riskAfterExit = Real.max (0.0, riskAfterEntry - dTotW - cTotW)
            in
              if y <= 0.0 then
                sweep (posExit', posEntry', riskAfterExit, sVal, cifPrev, accSteps)
              else
                let
                  val dVec = RealArray.vector dCause
                  val sNew =
                    if dTotW <= 0.0 then sVal
                    else if dTotW >= y then 0.0
                    else sVal * (1.0 - dTotW / y)
                  val cifNew = RealVector.tabulate (kCauses, fn c =>
                    RealVector.sub (cifPrev, c) + sVal * (RealVector.sub (dVec, c) / y))
                  val step = {
                    t = tCur,
                    y = y,
                    dTot = dTotW,
                    dCause = dVec,
                    sPrev = sVal,
                    sNew = sNew,
                    cif = cifNew
                  }
                in
                  sweep (posExit', posEntry', riskAfterExit, sNew, cifNew, step :: accSteps)
                end
            end

        val zeroCif = RealVector.tabulate (kCauses, fn _ => 0.0)
        val steps = Vector.fromList (sweep (0, 0, initRisk, 1.0, zeroCif, []))
        val m = Vector.length steps
        val zCrit = Dist.quantile stdNormal (0.5 + 0.5 * confLevel)

        val timesArr = RealArray.array (m, 0.0)
        val nRiskArr = RealArray.array (m, 0.0)
        val nEventArr = RealArray.array (m, 0.0)
        val survArr = RealArray.array (m, 0.0)
        val cifArr = RealArray.array (m * kCauses, 0.0)
        val varArr = RealArray.array (m * kCauses, 0.0)
        val seArr = RealArray.array (m * kCauses, 0.0)
        val loArr = RealArray.array (m * kCauses, 0.0)
        val hiArr = RealArray.array (m * kCauses, 0.0)

        (* Aalen (1978) exact variance of CIF_k(t_j) *)
        fun fillStep j =
          if j >= m then ()
          else
            let
              val st = Vector.sub (steps, j)
              val () = RealArray.update (timesArr, j, #t st)
              val () = RealArray.update (nRiskArr, j, #y st)
              val () = RealArray.update (nEventArr, j, #dTot st)
              val () = RealArray.update (survArr, j, #sNew st)
              fun fillCause c =
                if c >= kCauses then ()
                else
                  let
                    val fj = RealVector.sub (#cif st, c)
                    fun sumVar (u, acc) =
                      if u > j then acc
                      else
                        let
                          val su = Vector.sub (steps, u)
                          val yu = #y su
                          val du = #dTot su
                          val duk = RealVector.sub (#dCause su, c)
                          val fu = RealVector.sub (#cif su, c)
                          val diffF = fj - fu
                          val sPrevU = #sPrev su
                          val term1 =
                            if du > 0.0 andalso yu > du then
                              diffF * diffF * du / (yu * (yu - du))
                            else 0.0
                          val term2 =
                            if duk > 0.0 then
                              sPrevU * sPrevU * duk * (yu - duk) / (yu * yu * yu)
                            else 0.0
                          val term3 =
                            if duk > 0.0 then
                              ~2.0 * diffF * sPrevU * duk / (yu * yu)
                            else 0.0
                        in
                          sumVar (u + 1, acc + term1 + term2 + term3)
                        end
                    val v = Real.max (0.0, sumVar (0, 0.0))
                    val se = Math.sqrt v
                    val (lo, hi) =
                      if fj <= 0.0 then (0.0, 0.0)
                      else if fj >= 1.0 then (1.0, 1.0)
                      else if se <= 0.0 then (fj, fj)
                      else
                        let
                          val oneMinusF = 1.0 - fj
                          val seTheta = se / (oneMinusF * Real.abs (Math.ln oneMinusF))
                          val lo' = 1.0 - Math.pow (oneMinusF, Math.exp (~zCrit * seTheta))
                          val hi' = 1.0 - Math.pow (oneMinusF, Math.exp (zCrit * seTheta))
                        in
                          (Real.max (0.0, Real.min (1.0, lo')), Real.max (0.0, Real.min (1.0, hi')))
                        end
                    val idx = j * kCauses + c
                  in
                    RealArray.update (cifArr, idx, fj);
                    RealArray.update (varArr, idx, v);
                    RealArray.update (seArr, idx, se);
                    RealArray.update (loArr, idx, lo);
                    RealArray.update (hiArr, idx, hi);
                    fillCause (c + 1)
                  end
            in
              fillCause 0;
              fillStep (j + 1)
            end
        val () = fillStep 0
      in
        {
          times = T.fromRealVector ([m], RealArray.vector timesArr),
          causes = T.fromVector D.i64 ([kCauses], Vector.map Int64.fromInt causesVec),
          nRisk = T.fromRealVector ([m], RealArray.vector nRiskArr),
          nEvent = T.fromRealVector ([m], RealArray.vector nEventArr),
          overallSurvival = T.fromRealVector ([m], RealArray.vector survArr),
          cif = T.fromRealVector ([m, kCauses], RealArray.vector cifArr),
          variance = T.fromRealVector ([m, kCauses], RealArray.vector varArr),
          se = T.fromRealVector ([m, kCauses], RealArray.vector seArr),
          ciLo = T.fromRealVector ([m, kCauses], RealArray.vector loArr),
          ciHi = T.fromRealVector ([m, kCauses], RealArray.vector hiArr),
          nTotal = n,
          confLevel = confLevel
        }
      end)

  (* ---- 4. Non-Parametric Tests: survDiff & grayTest ---- *)

  fun survDiff {time, event, group, strata, weight} : surv_diff_result =
    translateBoundary (fn () =>
      let
        val (n, tv) = checkF64Vec1D ("time", NONE, time)
        val ev = checkBinaryEvent ("event", n, event)
        val grpRaw = checkI64Vec1D ("group", n, group)
        val (grpLabels, grpIdx) = factorizeI64 grpRaw
        val gCount = Vector.length grpLabels
        val () =
          if gCount < 2 then
            StatsError.fail (StatsError.InsufficientData, "survDiff requires at least 2 distinct groups")
          else ()
        val () =
          case weight of
            FlemingHarrington rho =>
              (checkFiniteReal ("rho", rho);
               if rho < 0.0 then
                 StatsError.fail (StatsError.InvalidConfig, "FlemingHarrington rho must be >= 0")
               else ())
          | _ => ()
        val (strCount, strIdx) =
          case strata of
            NONE => (1, Vector.tabulate (n, fn _ => 0))
          | SOME st =>
              let
                val stRaw = checkI64Vec1D ("strata", n, st)
                val (sLabels, sIdx) = factorizeI64 stRaw
              in
                (Vector.length sLabels, sIdx)
              end

        val nGroupArr = Array.array (gCount, 0)
        val obsArr = RealArray.array (gCount, 0.0)
        val expArr = RealArray.array (gCount, 0.0)
        val uArr = RealArray.array (gCount, 0.0)
        val vArr = RealArray.array (gCount * gCount, 0.0)
        val totEvRef = ref 0

        (* Group sample indices by stratum *)
        val strataLists = Array.array (strCount, [] : int list)
        val _ =
          let
            fun add i =
              if i >= n then ()
              else
                let
                  val g = Vector.sub (grpIdx, i)
                  val s = Vector.sub (strIdx, i)
                in
                  Array.update (nGroupArr, g, Array.sub (nGroupArr, g) + 1);
                  Array.update (strataLists, s, i :: Array.sub (strataLists, s));
                  add (i + 1)
                end
          in
            add 0
          end

        fun processStratum s =
          let
            val idxs = mergeSort (fn (i, j) =>
              Real.compare (RealVector.sub (tv, i), RealVector.sub (tv, j))) (Array.sub (strataLists, s))
            val ord = Vector.fromList idxs
            val ns = Vector.length ord
            val riskG = Array.array (gCount, 0)
            val _ =
              let
                fun initR pos =
                  if pos >= ns then ()
                  else
                    let val g = Vector.sub (grpIdx, Vector.sub (ord, pos))
                    in Array.update (riskG, g, Array.sub (riskG, g) + 1); initR (pos + 1) end
              in
                initR 0
              end
            fun sweep (pos, totalRisk, sKm, sPeto) =
              if pos >= ns then ()
              else
                let
                  val tCur = RealVector.sub (tv, Vector.sub (ord, pos))
                  val dG = Array.array (gCount, 0)
                  val totG = Array.array (gCount, 0)
                  fun consume (p, dTot, exitTot) =
                    if p >= ns then (p, dTot, exitTot)
                    else
                      let val idx = Vector.sub (ord, p)
                      in
                        if Real.== (RealVector.sub (tv, idx), tCur) then
                          let val g = Vector.sub (grpIdx, idx)
                          in
                            Array.update (totG, g, Array.sub (totG, g) + 1);
                            if Vector.sub (ev, idx) = 1 then
                              (Array.update (dG, g, Array.sub (dG, g) + 1);
                               consume (p + 1, dTot + 1, exitTot + 1))
                            else
                              consume (p + 1, dTot, exitTot + 1)
                          end
                        else (p, dTot, exitTot)
                      end
                  val (pos', dTot, exitTot) = consume (pos, 0, 0)
                  val yTot = Real.fromInt totalRisk
                  val dTotR = Real.fromInt dTot
                  val sPeto' =
                    if dTot > 0 then sPeto * (1.0 - dTotR / (yTot + 1.0)) else sPeto
                  val () =
                    if dTot > 0 andalso totalRisk > 0 then
                      let
                        val () = totEvRef := !totEvRef + dTot
                        val w =
                          case weight of
                            LogRank => 1.0
                          | PetoPeto => sPeto'
                          | GehanWilcoxon => yTot
                          | TaroneWare => Math.sqrt yTot
                          | FlemingHarrington rho =>
                              if Real.== (rho, 0.0) then 1.0 else Math.pow (sKm, rho)
                        fun updU g =
                          if g >= gCount then ()
                          else
                            let
                              val dg = Real.fromInt (Array.sub (dG, g))
                              val yg = Real.fromInt (Array.sub (riskG, g))
                              val eg = dTotR * (yg / yTot)
                            in
                              RealArray.update (obsArr, g, RealArray.sub (obsArr, g) + dg);
                              RealArray.update (expArr, g, RealArray.sub (expArr, g) + eg);
                              RealArray.update (uArr, g, RealArray.sub (uArr, g) + w * (dg - eg));
                              updU (g + 1)
                            end
                        val () = updU 0
                        val () =
                          if totalRisk > 1 then
                            let
                              val factor = w * w * (dTotR * (yTot - dTotR) / (yTot - 1.0))
                              fun updV1 g =
                                if g >= gCount then ()
                                else
                                  let
                                    val ygRatio = Real.fromInt (Array.sub (riskG, g)) / yTot
                                    fun updV2 h =
                                      if h >= gCount then ()
                                      else
                                        let
                                          val yhRatio = Real.fromInt (Array.sub (riskG, h)) / yTot
                                          val delta = if g = h then 1.0 else 0.0
                                          val vAdd = factor * ygRatio * (delta - yhRatio)
                                          val idx = g * gCount + h
                                        in
                                          RealArray.update (vArr, idx, RealArray.sub (vArr, idx) + vAdd);
                                          updV2 (h + 1)
                                        end
                                  in
                                    updV2 0;
                                    updV1 (g + 1)
                                  end
                            in
                              updV1 0
                            end
                          else ()
                      in
                        ()
                      end
                    else ()
                  val sKm' =
                    if dTot > 0 andalso totalRisk > 0 then
                      sKm * (1.0 - dTotR / yTot)
                    else sKm
                  fun decR g =
                    if g >= gCount then ()
                    else
                      (Array.update (riskG, g, Array.sub (riskG, g) - Array.sub (totG, g));
                       decR (g + 1))
                  val () = decR 0
                in
                  sweep (pos', totalRisk - exitTot, sKm', sPeto')
                end
          in
            sweep (0, ns, 1.0, 1.0)
          end

        val _ =
          let
            fun loop s = if s >= strCount then () else (processStratum s; loop (s + 1))
          in
            loop 0
          end

        val () =
          if !totEvRef = 0 then
            StatsError.fail (StatsError.InsufficientData, "survDiff requires at least one event")
          else ()

        val gm1 = gCount - 1
        val uSub = RealVector.tabulate (gm1, fn g => RealArray.sub (uArr, g))
        val vSub = RealVector.tabulate (gm1 * gm1, fn idx =>
          let val i = idx div gm1 val j = idx mod gm1
          in RealArray.sub (vArr, i * gCount + j) end)
        val (stat, df) = symQuadForm (gm1, vSub, uSub)
        val () =
          if df = 0 then
            StatsError.fail (StatsError.InsufficientData, "survDiff variance matrix is zero")
          else ()
        val pVal = chiSqUpperP (stat, df)
        val zOpt =
          if gCount = 2 then
            let val v00 = RealArray.sub (vArr, 0)
            in if v00 > 0.0 then SOME (RealArray.sub (uArr, 0) / Math.sqrt v00) else NONE end
          else NONE
      in
        {
          weight = weight,
          groupLabels = T.fromVector D.i64 ([gCount], grpLabels),
          n = T.fromVector D.i64 ([gCount], Vector.tabulate (gCount, fn g => Int64.fromInt (Array.sub (nGroupArr, g)))),
          observed = T.fromRealVector ([gCount], RealArray.vector obsArr),
          expected = T.fromRealVector ([gCount], RealArray.vector expArr),
          statistic = stat,
          df = df,
          pValue = pVal,
          zStat = zOpt
        }
      end)

  fun grayTest {time, event, group, cause} : gray_test_result =
    translateBoundary (fn () =>
      let
        val (n, tv) = checkF64Vec1D ("time", NONE, time)
        val ev = checkCompEvent ("event", n, event)
        val grpRaw = checkI64Vec1D ("group", n, group)
        val () =
          if cause <= 0 then
            StatsError.fail (StatsError.InvalidInput, "cause must be a positive integer")
          else ()
        val (grpLabels, grpIdx) = factorizeI64 grpRaw
        val gCount = Vector.length grpLabels
        val () =
          if gCount < 2 then
            StatsError.fail (StatsError.InsufficientData, "grayTest requires at least 2 distinct groups")
          else ()

        (* Group-specific Aalen-Johansen quantities at every global distinct event time *)
        val ord = sortIndices n (fn (i, j) => Real.compare (RealVector.sub (tv, i), RealVector.sub (tv, j)))
        val nInGroup = Array.array (gCount, 0)
        val _ =
          let fun cnt i = if i >= n then () else (Array.update (nInGroup, Vector.sub (grpIdx, i), Array.sub (nInGroup, Vector.sub (grpIdx, i)) + 1); cnt (i + 1))
          in cnt 0 end

        (* Step through all unique times where at least one failure (any cause) or censoring occurs *)
        val nRiskG = Array.array (gCount, 0)
        val _ = Array.copy {src = nInGroup, dst = nRiskG, di = 0}
        val sG = RealArray.array (gCount, 1.0)
        val fG = RealArray.array (gCount, 0.0)

        fun collectSteps (pos, acc) =
          if pos >= n then Vector.fromList (List.rev acc)
          else
            let
              val tCur = RealVector.sub (tv, Vector.sub (ord, pos))
              val d1G = Array.array (gCount, 0)
              val d2G = Array.array (gCount, 0)
              val totG = Array.array (gCount, 0)
              fun consume (p, d1Tot, d2Tot) =
                if p >= n then (p, d1Tot, d2Tot)
                else
                  let val idx = Vector.sub (ord, p)
                  in
                    if Real.== (RealVector.sub (tv, idx), tCur) then
                      let
                        val g = Vector.sub (grpIdx, idx)
                        val e = Vector.sub (ev, idx)
                      in
                        Array.update (totG, g, Array.sub (totG, g) + 1);
                        if e = cause then
                          (Array.update (d1G, g, Array.sub (d1G, g) + 1);
                           consume (p + 1, d1Tot + 1, d2Tot))
                        else if e > 0 then
                          (Array.update (d2G, g, Array.sub (d2G, g) + 1);
                           consume (p + 1, d1Tot, d2Tot + 1))
                        else
                          consume (p + 1, d1Tot, d2Tot)
                      end
                    else (p, d1Tot, d2Tot)
                  end
              val (pos', d1Tot, d2Tot) = consume (pos, 0, 0)
              val nVec = RealVector.tabulate (gCount, fn g => Real.fromInt (Array.sub (nRiskG, g)))
              val d1Vec = RealVector.tabulate (gCount, fn g => Real.fromInt (Array.sub (d1G, g)))
              val d2Vec = RealVector.tabulate (gCount, fn g => Real.fromInt (Array.sub (d2G, g)))
              val sPrevVec = RealVector.tabulate (gCount, fn g => RealArray.sub (sG, g))
              val fPrevVec = RealVector.tabulate (gCount, fn g => RealArray.sub (fG, g))
              val rVec = RealVector.tabulate (gCount, fn g =>
                let
                  val sg = RealVector.sub (sPrevVec, g)
                  val fg = RealVector.sub (fPrevVec, g)
                  val ng = RealVector.sub (nVec, g)
                in
                  if sg > 0.0 then ng * (1.0 - fg) / sg else 0.0
                end)
              val _ =
                let
                  fun upd g =
                    if g >= gCount then ()
                    else
                      let
                        val ng = RealVector.sub (nVec, g)
                        val d1 = RealVector.sub (d1Vec, g)
                        val d2 = RealVector.sub (d2Vec, g)
                        val sg = RealVector.sub (sPrevVec, g)
                        val fg = RealVector.sub (fPrevVec, g)
                      in
                        if ng > 0.0 andalso (d1 > 0.0 orelse d2 > 0.0) then
                          (RealArray.update (fG, g, fg + sg * (d1 / ng));
                           RealArray.update (sG, g, sg * Real.max (0.0, 1.0 - (d1 + d2) / ng)))
                        else ();
                        Array.update (nRiskG, g, Array.sub (nRiskG, g) - Array.sub (totG, g));
                        upd (g + 1)
                      end
                in
                  upd 0
                end
              val fNewVec = RealVector.tabulate (gCount, fn g => RealArray.sub (fG, g))
            in
              if d1Tot > 0 orelse d2Tot > 0 then
                let
                  val rTot =
                    let fun s (g, a) = if g >= gCount then a else s (g + 1, a + RealVector.sub (rVec, g))
                    in s (0, 0.0) end
                  val dLam1 = if rTot > 0.0 then Real.fromInt d1Tot / rTot else 0.0
                  val step = {
                    t = tCur,
                    nVec = nVec,
                    d1Vec = d1Vec,
                    d2Vec = d2Vec,
                    sPrev = sPrevVec,
                    fPrev = fPrevVec,
                    fNew = fNewVec,
                    rVec = rVec,
                    rTot = rTot,
                    dLam1 = dLam1,
                    hasCause = d1Tot > 0
                  }
                in
                  collectSteps (pos', step :: acc)
                end
              else
                collectSteps (pos', acc)
            end

        val steps = collectSteps (0, [])
        val m = Vector.length steps
        val hasTarget =
          let fun chk u = if u >= m then false else if #hasCause (Vector.sub (steps, u)) then true else chk (u + 1)
          in chk 0 end
        val () =
          if not hasTarget then
            StatsError.fail (StatsError.InsufficientData, "grayTest requires at least one failure of target cause")
          else ()

        (* Score vector z_g = sum_u (d1_{g, u} - R_{g, u} * dLam1_u) *)
        val zArr = RealArray.array (gCount, 0.0)
        val _ =
          let
            fun accZ u =
              if u >= m then ()
              else
                let val st = Vector.sub (steps, u)
                in
                  if #hasCause st andalso #rTot st > 0.0 then
                    let
                      fun upd g =
                        if g >= gCount then ()
                        else
                          let val contrib = RealVector.sub (#d1Vec st, g) - RealVector.sub (#rVec st, g) * (#dLam1 st)
                          in RealArray.update (zArr, g, RealArray.sub (zArr, g) + contrib); upd (g + 1) end
                    in
                      upd 0
                    end
                  else ();
                  accZ (u + 1)
                end
          in
            accZ 0
          end

        (* Backward pass computing suffix sums for Gray (1988) martingale variance *)
        val suffixSum = RealArray.array (gCount * gCount, 0.0)
        val covArr = RealArray.array (gCount * gCount, 0.0)
        val _ =
          let
            fun back u =
              if u < 0 then ()
              else
                let
                  val st = Vector.sub (steps, u)
                  val rTot = #rTot st
                  val dLam1 = #dLam1 st
                  (* First accumulate variance contribution at u using suffixSum_{v > u} *)
                  fun procM mGrp =
                    if mGrp >= gCount then ()
                    else
                      let
                        val nm = RealVector.sub (#nVec st, mGrp)
                      in
                        if nm > 0.0 then
                          let
                            val sPrevM = RealVector.sub (#sPrev st, mGrp)
                            val fPrevM = RealVector.sub (#fPrev st, mGrp)
                            val fNewM = RealVector.sub (#fNew st, mGrp)
                            val rm = RealVector.sub (#rVec st, mGrp)
                            val d1m = if rTot > 0.0 then rm * dLam1 else RealVector.sub (#d1Vec st, mGrp)
                            val d2m = RealVector.sub (#d2Vec st, mGrp)
                            val p1 = Real.min (1.0, Real.max (0.0, d1m / nm))
                            val p2 = Real.min (1.0, Real.max (0.0, d2m / nm))
                            val v11 = d1m * (1.0 - p1)
                            val v22 = d2m * (1.0 - p2)
                            val v12 = ~(d1m * p2)
                            val c1Scale = 1.0 - fNewM - sPrevM
                            val c2Scale = 1.0 - fNewM
                            val c1Vec = RealVector.tabulate (gCount, fn g =>
                              let
                                val agm = if rTot > 0.0 then (if g = mGrp then 1.0 else 0.0) - RealVector.sub (#rVec st, g) / rTot else 0.0
                                val suf = RealArray.sub (suffixSum, g * gCount + mGrp)
                              in
                                agm - (c1Scale / nm) * suf
                              end)
                            val c2Vec = RealVector.tabulate (gCount, fn g =>
                              let val suf = RealArray.sub (suffixSum, g * gCount + mGrp)
                              in ~(c2Scale / nm) * suf end)
                            fun updCov1 g =
                              if g >= gCount then ()
                              else
                                let
                                  val c1g = RealVector.sub (c1Vec, g)
                                  val c2g = RealVector.sub (c2Vec, g)
                                  fun updCov2 h =
                                    if h >= gCount then ()
                                    else
                                      let
                                        val c1h = RealVector.sub (c1Vec, h)
                                        val c2h = RealVector.sub (c2Vec, h)
                                        val addV = c1g * c1h * v11 + c2g * c2h * v22 + (c1g * c2h + c2g * c1h) * v12
                                        val idx = g * gCount + h
                                      in
                                        RealArray.update (covArr, idx, RealArray.sub (covArr, idx) + addV);
                                        updCov2 (h + 1)
                                      end
                                in
                                  updCov2 0;
                                  updCov1 (g + 1)
                                end
                          in
                            updCov1 0
                          end
                        else ();
                        procM (mGrp + 1)
                      end
                  val () = procM 0
                  (* Now add u's contribution to suffixSum for steps v < u *)
                  val () =
                    if #hasCause st andalso rTot > 0.0 then
                      let
                        fun updSufM mGrp =
                          if mGrp >= gCount then ()
                          else
                            let
                              val oneMinusF = 1.0 - RealVector.sub (#fPrev st, mGrp)
                              val weightM = if oneMinusF > 0.0 then RealVector.sub (#rVec st, mGrp) * dLam1 / oneMinusF else 0.0
                              fun updSufG g =
                                if g >= gCount then ()
                                else
                                  let
                                    val agm = (if g = mGrp then 1.0 else 0.0) - RealVector.sub (#rVec st, g) / rTot
                                    val idx = g * gCount + mGrp
                                  in
                                    RealArray.update (suffixSum, idx, RealArray.sub (suffixSum, idx) + agm * weightM);
                                    updSufG (g + 1)
                                  end
                            in
                              updSufG 0;
                              updSufM (mGrp + 1)
                            end
                      in
                        updSufM 0
                      end
                    else ()
                in
                  back (u - 1)
                end
          in
            back (m - 1)
          end

        val gm1 = gCount - 1
        val zSub = RealVector.tabulate (gm1, fn g => RealArray.sub (zArr, g))
        val vSub = RealVector.tabulate (gm1 * gm1, fn idx =>
          let val i = idx div gm1 val j = idx mod gm1
          in RealArray.sub (covArr, i * gCount + j) end)
        val (stat, df) = symQuadForm (gm1, vSub, zSub)
        val () =
          if df = 0 then
            StatsError.fail (StatsError.InsufficientData, "grayTest variance matrix is zero")
          else ()
        val pVal = chiSqUpperP (stat, df)
      in
        {
          cause = cause,
          groupLabels = T.fromVector D.i64 ([gCount], grpLabels),
          scores = T.fromRealVector ([gCount], RealArray.vector zArr),
          cov = T.fromRealVector ([gCount, gCount], RealArray.vector covArr),
          statistic = stat,
          df = df,
          pValue = pVal
        }
      end)

  (* ---- 5. Concordance (Harrell & Uno IPCW) ---- *)

  fun kmCensoringSurvival (
    n : int,
    tv : RealVector.vector,
    isCens : int vector,
    wv : RealVector.vector
  ) : RealVector.vector =
    (* Returns G(t_i-) for each observation i, where G(t) = P(C > t) *)
    let
      val ord = sortIndices n (fn (i, j) => Real.compare (RealVector.sub (tv, i), RealVector.sub (tv, j)))
      val gMinus = RealArray.array (n, 1.0)
      val totW =
        let fun s (i, acc) = if i >= n then acc else s (i + 1, acc + RealVector.sub (wv, i))
        in s (0, 0.0) end
      fun sweep (pos, riskW, gVal) =
        if pos >= n then ()
        else
          let
            val tCur = RealVector.sub (tv, Vector.sub (ord, pos))
            fun consume (p, dcW, exitW, idxs) =
              if p >= n then (p, dcW, exitW, idxs)
              else
                let val idx = Vector.sub (ord, p)
                in
                  if Real.== (RealVector.sub (tv, idx), tCur) then
                    let val w = RealVector.sub (wv, idx)
                    in
                      RealArray.update (gMinus, idx, gVal);
                      consume (p + 1,
                        if Vector.sub (isCens, idx) = 1 then dcW + w else dcW,
                        exitW + w,
                        idx :: idxs)
                    end
                  else (p, dcW, exitW, idxs)
                end
            val (pos', dcW, exitW, _) = consume (pos, 0.0, 0.0, [])
            val gNew =
              if dcW <= 0.0 orelse riskW <= 0.0 then gVal
              else if dcW >= riskW then 0.0
              else gVal * (1.0 - dcW / riskW)
          in
            sweep (pos', Real.max (0.0, riskW - exitW), gNew)
          end
      val () = sweep (0, totW, 1.0)
    in
      RealArray.vector gMinus
    end

  fun concordanceCore (
    n : int,
    tv : RealVector.vector,
    ev : int vector,
    rv : RealVector.vector,
    strIdx : int vector,
    strCount : int,
    wv : RealVector.vector,
    method : concordance_method
  ) : concordance_result =
    let
      val (useUno, tauOpt, gMinusOpt) =
        case method of
          HarrellC => (false, NONE, NONE)
        | UnoC tOpt =>
            let
              val () =
                case tOpt of
                  NONE => ()
                | SOME tau =>
                    (checkFiniteReal ("tau", tau);
                     if tau <= 0.0 then StatsError.fail (StatsError.InvalidConfig, "tau must be > 0") else ())
              val isCens = Vector.tabulate (n, fn i => if Vector.sub (ev, i) = 0 then 1 else 0)
              val gm = kmCensoringSurvival (n, tv, isCens, wv)
            in
              (true, tOpt, SOME gm)
            end

      val strataRows = Array.array (strCount, [] : int list)
      val _ =
        let fun add i = if i >= n then () else (Array.update (strataRows, Vector.sub (strIdx, i), i :: Array.sub (strataRows, Vector.sub (strIdx, i))); add (i + 1))
        in add 0 end

      val scorePerObs = RealArray.array (n, 0.0)
      val weightPerObs = RealArray.array (n, 0.0)
      val concRef = ref 0.0
      val discRef = ref 0.0
      val tiedRiskRef = ref 0.0
      val tiedTimeRef = ref 0.0

      fun procStratum s =
        let
          val idxs = Vector.fromList (Array.sub (strataRows, s))
          val ns = Vector.length idxs
          fun outer a =
            if a >= ns then ()
            else
              let
                val i = Vector.sub (idxs, a)
                val ti = RealVector.sub (tv, i)
                val ei = Vector.sub (ev, i)
                val ri = RealVector.sub (rv, i)
                val wi = RealVector.sub (wv, i)
                val tauOk =
                  case tauOpt of
                    NONE => true
                  | SOME tau => ti <= tau
              in
                if ei = 1 andalso tauOk then
                  let
                    val ipcw =
                      case gMinusOpt of
                        NONE => 1.0
                      | SOME gm =>
                          let val g = RealVector.sub (gm, i)
                          in if g > 1.0e~12 then 1.0 / (g * g) else 0.0 end
                    fun inner b =
                      if b >= ns then ()
                      else
                        let
                          val j = Vector.sub (idxs, b)
                        in
                          if i = j then inner (b + 1)
                          else
                            let
                              val tj = RealVector.sub (tv, j)
                              val ej = Vector.sub (ev, j)
                              val rj = RealVector.sub (rv, j)
                              val wj = RealVector.sub (wv, j)
                            in
                              if ti < tj orelse (Real.== (ti, tj) andalso ej = 0 andalso not useUno) then
                                let
                                  val pw = wi * wj * ipcw
                                  val (cAdd, dAdd, trAdd, sgn) =
                                    if ri > rj then (pw, 0.0, 0.0, 1.0)
                                    else if ri < rj then (0.0, pw, 0.0, 0.0)
                                    else (0.0, 0.0, pw, 0.5)
                                in
                                  concRef := !concRef + cAdd;
                                  discRef := !discRef + dAdd;
                                  tiedRiskRef := !tiedRiskRef + trAdd;
                                  RealArray.update (scorePerObs, i, RealArray.sub (scorePerObs, i) + pw * sgn);
                                  RealArray.update (weightPerObs, i, RealArray.sub (weightPerObs, i) + pw);
                                  RealArray.update (scorePerObs, j, RealArray.sub (scorePerObs, j) + pw * sgn);
                                  RealArray.update (weightPerObs, j, RealArray.sub (weightPerObs, j) + pw);
                                  inner (b + 1)
                                end
                              else if Real.== (ti, tj) andalso ej = 1 andalso i < j then
                                (tiedTimeRef := !tiedTimeRef + wi * wj; inner (b + 1))
                              else inner (b + 1)
                            end
                        end
                  in
                    if ipcw > 0.0 then inner 0 else ();
                    outer (a + 1)
                  end
                else outer (a + 1)
              end
        in
          outer 0
        end

      val _ =
        let fun loop s = if s >= strCount then () else (procStratum s; loop (s + 1))
        in loop 0 end

      val totPairs = !concRef + !discRef + !tiedRiskRef
      val () =
        if totPairs <= 0.0 then
          StatsError.fail (StatsError.InsufficientData, "no comparable pairs for concordance")
        else ()
      val cIdx = (!concRef + 0.5 * !tiedRiskRef) / totPairs

      (* Infinitesimal jackknife SE for C-index *)
      val se =
        let
          fun sumSq (i, acc) =
            if i >= n then acc
            else
              let
                val wi = RealArray.sub (weightPerObs, i)
                val si = RealArray.sub (scorePerObs, i)
                val u = (si - cIdx * wi) / totPairs
              in
                sumSq (i + 1, acc + u * u)
              end
        in
          Math.sqrt (Real.max (0.0, sumSq (0, 0.0)))
        end
    in
      {
        cIndex = cIdx,
        se = se,
        concordant = !concRef,
        discordant = !discRef,
        tiedRisk = !tiedRiskRef,
        tiedTime = !tiedTimeRef,
        nPairs = totPairs
      }
    end

  fun concordance {method, strata, weights} {time, event, riskScore} : concordance_result =
    translateBoundary (fn () =>
      let
        val (n, tv) = checkF64Vec1D ("time", NONE, time)
        val ev = checkBinaryEvent ("event", n, event)
        val (_, rv) = checkF64Vec1D ("riskScore", SOME n, riskScore)
        val wv = checkWeights (n, weights)
        val (strCount, strIdx) =
          case strata of
            NONE => (1, Vector.tabulate (n, fn _ => 0))
          | SOME st =>
              let val (sLabels, sIdx) = factorizeI64 (checkI64Vec1D ("strata", n, st))
              in (Vector.length sLabels, sIdx) end
      in
        concordanceCore (n, tv, ev, rv, strIdx, strCount, wv, method)
      end)

  (* ---- 6. Cox Proportional Hazards Model (Breslow / Efron / Exact / Counting-Process / Strata / Ridge / Robust) ---- *)

  fun exactTieLogLikGradHess (
    p : int,
    m : int,
    riskIdxs : int vector,
    deathIdxs : int vector,
    eta : RealVector.vector,
    x : RealVector.vector
  ) : real * RealVector.vector * RealVector.vector =
    (* Exact conditional logistic DP over risk set riskIdxs with m tied deaths.
       Processes subjects in descending order of eta with graded + uniform rescaling
       so d0[1..m] never underflows into subnormals and returns (llGroup, xBar, covMat). *)
    let
      val nR = Vector.length riskIdxs
      val sortedRisk =
        Vector.fromList (mergeSort (fn (i, j) =>
          Real.compare (RealVector.sub (eta, j), RealVector.sub (eta, i)))
          (List.tabulate (nR, fn u => Vector.sub (riskIdxs, u))))
      val d0 = RealArray.array (m + 1, 0.0)
      val d1 = RealArray.array ((m + 1) * p, 0.0)
      val d2 = RealArray.array ((m + 1) * p * p, 0.0)
      val () = RealArray.update (d0, 0, 1.0)
      val shiftRef = ref (RealVector.sub (eta, Vector.sub (sortedRisk, 0)))
      val logScaleRef = ref 0.0

      fun stepSubject u =
        if u >= nR then ()
        else
          let
            val idx = Vector.sub (sortedRisk, u)
            val etaU = RealVector.sub (eta, idx)
            val kPrev = Int.min (m, u)
            val () =
              if kPrev >= 1 andalso etaU < !shiftRef then
                let
                  val maxD0Pos =
                    let
                      fun mx (k, best) =
                        if k > kPrev then best
                        else mx (k + 1, Real.max (best, RealArray.sub (d0, k)))
                    in mx (1, 0.0) end
                in
                  if etaU - !shiftRef < ~10.0 orelse maxD0Pos < 1.0e~50 then
                    let
                      val delta = !shiftRef - etaU
                      val logFactor =
                        let
                          fun mx (k, best) =
                            if k > kPrev then best
                            else
                              let val dk = RealArray.sub (d0, k)
                              in
                                if dk > 0.0 then
                                  mx (k + 1, Real.max (best, Math.ln dk + Real.fromInt k * delta))
                                else mx (k + 1, best)
                              end
                        in mx (0, Real.negInf) end
                      fun rescaleK k =
                        if k > kPrev then ()
                        else
                          let
                            val logMult = Real.fromInt k * delta - logFactor
                            val mult = if logMult < ~745.0 then 0.0 else Math.exp logMult
                            val d1Off = k * p
                            val d2Off = k * p * p
                            fun sc1 a =
                              if a >= p then ()
                              else (RealArray.update (d1, d1Off + a, RealArray.sub (d1, d1Off + a) * mult); sc1 (a + 1))
                            fun sc2 ab =
                              if ab >= p * p then ()
                              else (RealArray.update (d2, d2Off + ab, RealArray.sub (d2, d2Off + ab) * mult); sc2 (ab + 1))
                          in
                            RealArray.update (d0, k, RealArray.sub (d0, k) * mult);
                            sc1 0;
                            sc2 0;
                            rescaleK (k + 1)
                          end
                    in
                      rescaleK 0;
                      shiftRef := etaU;
                      logScaleRef := !logScaleRef + logFactor
                    end
                  else ()
                end
              else ()
            val w = Math.exp (etaU - !shiftRef)
            val xOff = idx * p
            val kCur = Int.min (m, u + 1)
            fun loopK k =
              if k < 1 then ()
              else
                let
                  val km1 = k - 1
                  val prev0 = RealArray.sub (d0, km1)
                in
                  if prev0 > 0.0 orelse RealArray.sub (d0, k) > 0.0 then
                    let
                      val d1Km1Off = km1 * p
                      val d1KOff = k * p
                      val d2Km1Off = km1 * p * p
                      val d2KOff = k * p * p
                      fun upd2 a =
                        if a >= p then ()
                        else
                          let
                            val xa = RealVector.sub (x, xOff + a)
                            val d1a = RealArray.sub (d1, d1Km1Off + a)
                            fun upd2b b =
                              if b >= p then ()
                              else
                                let
                                  val xb = RealVector.sub (x, xOff + b)
                                  val d1b = RealArray.sub (d1, d1Km1Off + b)
                                  val add2 = w * (RealArray.sub (d2, d2Km1Off + a * p + b)
                                                  + d1a * xb + xa * d1b + prev0 * xa * xb)
                                  val dst = d2KOff + a * p + b
                                in
                                  RealArray.update (d2, dst, RealArray.sub (d2, dst) + add2);
                                  upd2b (b + 1)
                                end
                          in
                            upd2b 0;
                            upd2 (a + 1)
                          end
                      val () = upd2 0
                      fun upd1 a =
                        if a >= p then ()
                        else
                          let
                            val xa = RealVector.sub (x, xOff + a)
                            val add1 = w * (RealArray.sub (d1, d1Km1Off + a) + prev0 * xa)
                            val dst = d1KOff + a
                          in
                            RealArray.update (d1, dst, RealArray.sub (d1, dst) + add1);
                            upd1 (a + 1)
                          end
                      val () = upd1 0
                      val () = RealArray.update (d0, k, RealArray.sub (d0, k) + w * prev0)
                    in
                      ()
                    end
                  else ();
                  loopK (k - 1)
                end
            val () = loopK kCur
            (* Uniform rescaling to prevent overflow *)
            val maxD0 =
              let
                fun mx (k, best) =
                  if k > kCur then best else mx (k + 1, Real.max (best, RealArray.sub (d0, k)))
              in
                mx (0, 0.0)
              end
            val () =
              if maxD0 > 1.0e100 then
                let
                  val inv = 1.0 / maxD0
                  fun sc0 k = if k > kCur then () else (RealArray.update (d0, k, RealArray.sub (d0, k) * inv); sc0 (k + 1))
                  fun sc1 k = if k >= (kCur + 1) * p then () else (RealArray.update (d1, k, RealArray.sub (d1, k) * inv); sc1 (k + 1))
                  fun sc2 k = if k >= (kCur + 1) * p * p then () else (RealArray.update (d2, k, RealArray.sub (d2, k) * inv); sc2 (k + 1))
                in
                  sc0 0; sc1 0; sc2 0;
                  logScaleRef := !logScaleRef + Math.ln maxD0
                end
              else ()
          in
            stepSubject (u + 1)
          end
      val () = stepSubject 0
      val denom = RealArray.sub (d0, m)
      val finalShift = !shiftRef
      val etaDeadShifted =
        let
          fun s (u, a) =
            if u >= m then a
            else s (u + 1, a + (RealVector.sub (eta, Vector.sub (deathIdxs, u)) - finalShift))
        in s (0, 0.0) end
      val llGroup = Real.min (0.0, etaDeadShifted - (!logScaleRef + Math.ln denom))
      val xBar = RealVector.tabulate (p, fn a => RealArray.sub (d1, m * p + a) / denom)
      val covMat = RealVector.tabulate (p * p, fn idx =>
        let
          val a = idx div p
          val b = idx mod p
        in
          RealArray.sub (d2, m * p * p + a * p + b) / denom
          - RealVector.sub (xBar, a) * RealVector.sub (xBar, b)
        end)
    in
      (llGroup, xBar, covMat)
    end

  fun fitCoxPh {
    time, event, x, startTime, strata, offset, weights, cluster,
    robust, tieMethod, ridge, featureNames, alpha, maxIter, tol
  } : cox_fit =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val () = checkMaxIterAndTol (maxIter, tol)
        val () = checkFiniteReal ("ridge", ridge)
        val () =
          if ridge < 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "ridge penalty must be >= 0")
          else ()
        val (n, tv) = checkF64Vec1D ("time", NONE, time)
        val ev = checkBinaryEvent ("event", n, event)
        val (p, xvRaw, fNames) = checkDesign (x, n, featureNames)
        val wv = checkWeights (n, weights)
        val () =
          if tieMethod = TieExact andalso Option.isSome weights then
            let
              fun chkUnit i =
                if i >= n then ()
                else if Real.abs (RealVector.sub (wv, i) - 1.0) > 1.0e~12 then
                  StatsError.fail (StatsError.InvalidConfig, "TieExact does not support non-unit observation weights")
                else chkUnit (i + 1)
            in
              chkUnit 0
            end
          else ()
        val startVecOpt =
          case startTime of
            NONE => NONE
          | SOME st =>
              let
                val (_, sv) = checkF64Vec1D ("startTime", SOME n, st)
                fun chk i =
                  if i >= n then ()
                  else if RealVector.sub (sv, i) >= RealVector.sub (tv, i) then
                    StatsError.fail (StatsError.InvalidInput, "startTime must be strictly less than time")
                  else chk (i + 1)
                val () = chk 0
              in
                SOME sv
              end
        val offVec =
          case offset of
            NONE => RealVector.tabulate (n, fn _ => 0.0)
          | SOME ot => #2 (checkF64Vec1D ("offset", SOME n, ot))
        val (strCount, strIdx) =
          case strata of
            NONE => (1, Vector.tabulate (n, fn _ => 0))
          | SOME st =>
              let val (sLabels, sIdx) = factorizeI64 (checkI64Vec1D ("strata", n, st))
              in (Vector.length sLabels, sIdx) end
        val clusterOpt =
          case cluster of
            NONE => NONE
          | SOME ct =>
              let val (cLabels, cIdx) = factorizeI64 (checkI64Vec1D ("cluster", n, ct))
              in SOME (Vector.length cLabels, cIdx) end

        val nEvents =
          let fun cnt (i, a) = if i >= n then a else cnt (i + 1, a + Vector.sub (ev, i))
          in cnt (0, 0) end
        val () =
          if nEvents = 0 then
            StatsError.fail (StatsError.InsufficientData, "fitCoxPh requires at least one event")
          else ()

        (* Center x for numerical stability; Cox partial likelihood is shift-invariant *)
        val xMeans = RealVector.tabulate (p, fn j =>
          let
            fun s (i, acc) = if i >= n then acc else s (i + 1, acc + RealVector.sub (xvRaw, i * p + j))
          in
            s (0, 0.0) / Real.fromInt n
          end)
        val xv = RealVector.tabulate (n * p, fn idx =>
          RealVector.sub (xvRaw, idx) - RealVector.sub (xMeans, idx mod p))

        (* Partition observations by stratum, sorted by stop time ascending *)
        val strataSorted =
          let
            val buckets = Array.array (strCount, [] : int list)
            fun add i =
              if i >= n then ()
              else (Array.update (buckets, Vector.sub (strIdx, i), i :: Array.sub (buckets, Vector.sub (strIdx, i))); add (i + 1))
            val () = add 0
          in
            Vector.tabulate (strCount, fn s =>
              Vector.fromList (mergeSort (fn (i, j) =>
                Real.compare (RealVector.sub (tv, i), RealVector.sub (tv, j))) (Array.sub (buckets, s))))
          end

        (* Pre-group unique event times per stratum *)
        val strataEventGroups = Vector.tabulate (strCount, fn s =>
          let
            val ord = Vector.sub (strataSorted, s)
            val ns = Vector.length ord
            fun build (pos, acc) =
              if pos >= ns then Vector.fromList (List.rev acc)
              else
                let
                  val tCur = RealVector.sub (tv, Vector.sub (ord, pos))
                  fun consume (q, dIdxs, anyEnd) =
                    if q >= ns then (q, List.rev dIdxs)
                    else
                      let val idx = Vector.sub (ord, q)
                      in
                        if Real.== (RealVector.sub (tv, idx), tCur) then
                          consume (q + 1, if Vector.sub (ev, idx) = 1 then idx :: dIdxs else dIdxs, true)
                        else (q, List.rev dIdxs)
                      end
                  val (pos', dIdxs) = consume (pos, [], false)
                in
                  case dIdxs of
                    [] => build (pos', acc)
                  | _ => build (pos', {t = tCur, stopStartPos = pos, deaths = Vector.fromList dIdxs} :: acc)
                end
          in
            build (0, [])
          end)

        (* Evaluate partial log-likelihood, gradient, and negative Hessian at beta
           using max-shifted log-sum-exp in every risk set to prevent exp overflow/underflow. *)
        fun evalCox (beta : RealVector.vector, wantGradHess : bool)
          : real * RealVector.vector * RealVector.vector =
          let
            val etaArr = RealArray.array (n, 0.0)
            val nonFinRef = ref false
            val _ =
              let
                fun comp i =
                  if i >= n then ()
                  else
                    let
                      val xOff = i * p
                      fun dot (j, acc) =
                        if j >= p then acc
                        else dot (j + 1, acc + RealVector.sub (xv, xOff + j) * RealVector.sub (beta, j))
                      val e = dot (0, RealVector.sub (offVec, i))
                    in
                      if not (Real.isFinite e) then nonFinRef := true
                      else RealArray.update (etaArr, i, e);
                      comp (i + 1)
                    end
              in
                comp 0
              end
          in
            if !nonFinRef then
              (Real.negInf, RealVector.tabulate (p, fn _ => 0.0), RealVector.tabulate (p * p, fn _ => 0.0))
            else
              let
                val etaVec = RealArray.vector etaArr
                val llRef = ref 0.0
                val gArr = RealArray.array (p, 0.0)
                val hArr = RealArray.array (p * p, 0.0)

                fun procStratum s =
                  let
                    val ord = Vector.sub (strataSorted, s)
                    val ns = Vector.length ord
                    val evGroups = Vector.sub (strataEventGroups, s)
                    val ne = Vector.length evGroups

                    fun useBackwardSweep () =
                      (* Exact O(ns * p^2) backward sweep with dynamic max-shift and zero subtraction *)
                      let
                        val s0Ref = ref 0.0
                        val s1Arr = RealArray.array (p, 0.0)
                        val s2Arr = RealArray.array (p * p, 0.0)
                        val shiftRef = ref (if ns > 0 then RealVector.sub (etaVec, Vector.sub (ord, ns - 1)) else 0.0)

                        fun rescaleRisk (scale : real) =
                          let
                            val () = s0Ref := !s0Ref * scale
                          in
                            if wantGradHess then
                              let
                                fun sc1 a = if a >= p then () else (RealArray.update (s1Arr, a, RealArray.sub (s1Arr, a) * scale); sc1 (a + 1))
                                fun sc2 ab = if ab >= p * p then () else (RealArray.update (s2Arr, ab, RealArray.sub (s2Arr, ab) * scale); sc2 (ab + 1))
                              in sc1 0; sc2 0 end
                            else ()
                          end

                        fun addRiskSubject (idx : int, shift : real) =
                          let
                            val r = RealVector.sub (wv, idx) * Math.exp (RealVector.sub (etaVec, idx) - shift)
                            val xOff = idx * p
                            val () = s0Ref := !s0Ref + r
                          in
                            if wantGradHess then
                              let
                                fun upd a =
                                  if a >= p then ()
                                  else
                                    let
                                      val rxa = r * RealVector.sub (xv, xOff + a)
                                      fun upd2 b =
                                        if b >= p then ()
                                        else
                                          let val dst = a * p + b
                                          in
                                            RealArray.update (s2Arr, dst, RealArray.sub (s2Arr, dst) + rxa * RealVector.sub (xv, xOff + b));
                                            upd2 (b + 1)
                                          end
                                    in
                                      RealArray.update (s1Arr, a, RealArray.sub (s1Arr, a) + rxa);
                                      upd2 0;
                                      upd (a + 1)
                                    end
                              in
                                upd 0
                              end
                            else ()
                          end

                        val dW1Arr = if wantGradHess then RealArray.array (p, 0.0) else RealArray.array (0, 0.0)
                        val dW2Arr = if wantGradHess then RealArray.array (p * p, 0.0) else RealArray.array (0, 0.0)
                        val xDeadSum = if wantGradHess then RealArray.array (p, 0.0) else RealArray.array (0, 0.0)
                        fun zeroArr (a, mLen) =
                          let fun z k = if k >= mLen then () else (RealArray.update (a, k, 0.0); z (k + 1))
                          in z 0 end

                        fun back pos =
                          if pos < 0 then ()
                          else
                            let
                              val tCur = RealVector.sub (tv, Vector.sub (ord, pos))
                              fun findGroupBounds (q, mx) =
                                if q < 0 then (q, mx)
                                else
                                  let val idx = Vector.sub (ord, q)
                                  in
                                    if Real.== (RealVector.sub (tv, idx), tCur) then
                                      findGroupBounds (q - 1, Real.max (mx, RealVector.sub (etaVec, idx)))
                                    else (q, mx)
                                  end
                              val (pos', groupMax) = findGroupBounds (pos, !shiftRef)
                              val () =
                                if groupMax > !shiftRef then
                                  (rescaleRisk (Math.exp (!shiftRef - groupMax));
                                   shiftRef := groupMax)
                                else ()
                              val shift = !shiftRef
                              val () =
                                if wantGradHess then
                                  (zeroArr (dW1Arr, p); zeroArr (dW2Arr, p * p); zeroArr (xDeadSum, p))
                                else ()
                              (* Add censored subjects at tCur to survivor risk set; accumulate deaths separately *)
                              fun consumeGroup (q, wD, etaDSh, dS0, mJ) =
                                if q <= pos' then (wD, etaDSh, dS0, mJ)
                                else
                                  let val idx = Vector.sub (ord, q)
                                  in
                                    if Vector.sub (ev, idx) = 1 then
                                      let
                                        val w = RealVector.sub (wv, idx)
                                        val etaSh = RealVector.sub (etaVec, idx) - shift
                                        val r = w * Math.exp etaSh
                                        val xOff = idx * p
                                        val () =
                                          if wantGradHess then
                                            let
                                              fun upd a =
                                                if a >= p then ()
                                                else
                                                  let
                                                    val xa = RealVector.sub (xv, xOff + a)
                                                    val rxa = r * xa
                                                    fun upd2 b =
                                                      if b >= p then ()
                                                      else
                                                        let val dst = a * p + b
                                                        in
                                                          RealArray.update (dW2Arr, dst, RealArray.sub (dW2Arr, dst) + rxa * RealVector.sub (xv, xOff + b));
                                                          upd2 (b + 1)
                                                        end
                                                  in
                                                    RealArray.update (xDeadSum, a, RealArray.sub (xDeadSum, a) + w * xa);
                                                    RealArray.update (dW1Arr, a, RealArray.sub (dW1Arr, a) + rxa);
                                                    upd2 0;
                                                    upd (a + 1)
                                                  end
                                            in
                                              upd 0
                                            end
                                          else ()
                                      in
                                        consumeGroup (q - 1, wD + w, etaDSh + w * etaSh, dS0 + r, mJ + 1)
                                      end
                                    else
                                      (addRiskSubject (idx, shift);
                                       consumeGroup (q - 1, wD, etaDSh, dS0, mJ))
                                  end
                              val (wD, etaDSh, dS0, mJ) = consumeGroup (pos, 0.0, 0.0, 0.0, 0)
                              val survS0 = !s0Ref
                              val s0Tot = survS0 + dS0
                              val () =
                                if mJ > 0 andalso s0Tot > 0.0 then
                                  (case tieMethod of
                                     TieBreslow =>
                                       let
                                         val () = llRef := !llRef + etaDSh - wD * Math.ln s0Tot
                                       in
                                         if wantGradHess then
                                           let
                                             val xBar = RealVector.tabulate (p, fn a =>
                                               (RealArray.sub (s1Arr, a) + RealArray.sub (dW1Arr, a)) / s0Tot)
                                             fun upd a =
                                               if a >= p then ()
                                               else
                                                 let
                                                   val xaBar = RealVector.sub (xBar, a)
                                                   val () = RealArray.update (gArr, a, RealArray.sub (gArr, a) + RealArray.sub (xDeadSum, a) - wD * xaBar)
                                                   fun upd2 b =
                                                     if b >= p then ()
                                                     else
                                                       let
                                                         val dst = a * p + b
                                                         val vab = (RealArray.sub (s2Arr, dst) + RealArray.sub (dW2Arr, dst)) / s0Tot - xaBar * RealVector.sub (xBar, b)
                                                       in
                                                         RealArray.update (hArr, dst, RealArray.sub (hArr, dst) + wD * vab);
                                                         upd2 (b + 1)
                                                       end
                                                 in
                                                   upd2 0;
                                                   upd (a + 1)
                                                 end
                                           in
                                             upd 0
                                           end
                                         else ()
                                       end
                                   | _ => (* TieEfron: zero-cancellation survS0 + (1 - c) * dS0 *)
                                       let
                                         val wAvg = wD / Real.fromInt mJ
                                         fun efronLoop ell =
                                           if ell >= mJ then ()
                                           else
                                             let
                                               val oneMinusC = Real.fromInt (mJ - ell) / Real.fromInt mJ
                                               val a0 = survS0 + oneMinusC * dS0
                                               val () = llRef := !llRef - wAvg * Math.ln a0
                                             in
                                               if wantGradHess then
                                                 let
                                                   val xBar = RealVector.tabulate (p, fn a =>
                                                     (RealArray.sub (s1Arr, a) + oneMinusC * RealArray.sub (dW1Arr, a)) / a0)
                                                   fun upd a =
                                                     if a >= p then ()
                                                     else
                                                       let
                                                         val xaBar = RealVector.sub (xBar, a)
                                                         val () = RealArray.update (gArr, a, RealArray.sub (gArr, a) - wAvg * xaBar)
                                                         fun upd2 b =
                                                           if b >= p then ()
                                                           else
                                                             let
                                                               val dst = a * p + b
                                                               val c2 = RealArray.sub (s2Arr, dst) + oneMinusC * RealArray.sub (dW2Arr, dst)
                                                               val vab = c2 / a0 - xaBar * RealVector.sub (xBar, b)
                                                             in
                                                               RealArray.update (hArr, dst, RealArray.sub (hArr, dst) + wAvg * vab);
                                                               upd2 (b + 1)
                                                             end
                                                       in
                                                         upd2 0;
                                                         upd (a + 1)
                                                       end
                                                 in
                                                   upd 0
                                                 end
                                               else ();
                                               efronLoop (ell + 1)
                                             end
                                       in
                                         llRef := !llRef + etaDSh;
                                         if wantGradHess then
                                           let fun addDead a = if a >= p then () else (RealArray.update (gArr, a, RealArray.sub (gArr, a) + RealArray.sub (xDeadSum, a)); addDead (a + 1))
                                           in addDead 0 end
                                         else ();
                                         efronLoop 0
                                       end)
                                else ()
                              (* Merge deaths at tCur into risk set for earlier times *)
                              val () =
                                if mJ > 0 then
                                  let
                                    val () = s0Ref := s0Tot
                                  in
                                    if wantGradHess then
                                      let
                                        fun add1 a = if a >= p then () else (RealArray.update (s1Arr, a, RealArray.sub (s1Arr, a) + RealArray.sub (dW1Arr, a)); add1 (a + 1))
                                        fun add2 ab = if ab >= p * p then () else (RealArray.update (s2Arr, ab, RealArray.sub (s2Arr, ab) + RealArray.sub (dW2Arr, ab)); add2 (ab + 1))
                                      in add1 0; add2 0 end
                                    else ()
                                  end
                                else ()
                            in
                              back pos'
                            end
                      in
                        back (ns - 1)
                      end

                    fun useExplicitRiskSets () =
                      (* Exact risk set evaluation for counting-process startTime or TieExact with per-risk-set max-shift *)
                      let
                        fun procGroup gIdx =
                          if gIdx >= ne then ()
                          else
                            let
                              val {t = tCur, stopStartPos, deaths} = Vector.sub (evGroups, gIdx)
                              val mJ = Vector.length deaths
                              (* Risk set: stop >= tCur (positions stopStartPos..ns-1) and start < tCur *)
                              val riskList =
                                let
                                  fun collect (q, acc) =
                                    if q >= ns then List.rev acc
                                    else
                                      let val idx = Vector.sub (ord, q)
                                      in
                                        case startVecOpt of
                                          NONE => collect (q + 1, idx :: acc)
                                        | SOME sv =>
                                            if RealVector.sub (sv, idx) < tCur then
                                              collect (q + 1, idx :: acc)
                                            else collect (q + 1, acc)
                                      end
                                in
                                  collect (stopStartPos, [])
                                end
                            in
                              if tieMethod = TieExact andalso mJ > 1 then
                                let
                                  val riskVec = Vector.fromList riskList
                                  val (llGroup, xBar, covMat) = exactTieLogLikGradHess (p, mJ, riskVec, deaths, etaVec, xv)
                                  val () = llRef := !llRef + llGroup
                                in
                                  if wantGradHess then
                                    let
                                      fun addDead u =
                                        if u >= mJ then ()
                                        else
                                          let
                                            val idx = Vector.sub (deaths, u)
                                            val xOff = idx * p
                                            fun addA a =
                                              if a >= p then ()
                                              else (RealArray.update (gArr, a, RealArray.sub (gArr, a) + RealVector.sub (xv, xOff + a)); addA (a + 1))
                                          in
                                            addA 0; addDead (u + 1)
                                          end
                                      val () = addDead 0
                                      fun upd a =
                                        if a >= p then ()
                                        else
                                          let
                                            val () = RealArray.update (gArr, a, RealArray.sub (gArr, a) - RealVector.sub (xBar, a))
                                            fun upd2 b =
                                              if b >= p then ()
                                              else
                                                let val dst = a * p + b
                                                in
                                                  RealArray.update (hArr, dst, RealArray.sub (hArr, dst) + RealVector.sub (covMat, dst));
                                                  upd2 (b + 1)
                                                end
                                          in
                                            upd2 0; upd (a + 1)
                                          end
                                    in
                                      upd 0
                                    end
                                  else ()
                                end
                              else
                                let
                                  val shift =
                                    List.foldl (fn (idx, mx) => Real.max (mx, RealVector.sub (etaVec, idx)))
                                      Real.negInf riskList
                                  val survS0 = ref 0.0
                                  val survS1 = RealArray.array (p, 0.0)
                                  val survS2 = RealArray.array (p * p, 0.0)
                                  fun accRisk [] = ()
                                    | accRisk (idx :: rest) =
                                        if Real.== (RealVector.sub (tv, idx), tCur) andalso Vector.sub (ev, idx) = 1 then
                                          accRisk rest
                                        else
                                          let
                                            val r = RealVector.sub (wv, idx) * Math.exp (RealVector.sub (etaVec, idx) - shift)
                                            val xOff = idx * p
                                            val () = survS0 := !survS0 + r
                                          in
                                            if wantGradHess then
                                              let
                                                fun upd a =
                                                  if a >= p then ()
                                                  else
                                                    let
                                                      val rxa = r * RealVector.sub (xv, xOff + a)
                                                      fun upd2 b =
                                                        if b >= p then ()
                                                        else
                                                          let val dst = a * p + b
                                                          in
                                                            RealArray.update (survS2, dst, RealArray.sub (survS2, dst) + rxa * RealVector.sub (xv, xOff + b));
                                                            upd2 (b + 1)
                                                          end
                                                    in
                                                      RealArray.update (survS1, a, RealArray.sub (survS1, a) + rxa);
                                                      upd2 0; upd (a + 1)
                                                    end
                                              in
                                                upd 0
                                              end
                                            else ();
                                            accRisk rest
                                          end
                                  val () = accRisk riskList
                                  val dS0 = ref 0.0
                                  val dW1 = RealArray.array (p, 0.0)
                                  val dW2 = RealArray.array (p * p, 0.0)
                                  val xDead = RealArray.array (p, 0.0)
                                  val wD = ref 0.0
                                  val etaDSh = ref 0.0
                                  fun accDead u =
                                    if u >= mJ then ()
                                    else
                                      let
                                        val idx = Vector.sub (deaths, u)
                                        val w = RealVector.sub (wv, idx)
                                        val etaSh = RealVector.sub (etaVec, idx) - shift
                                        val r = w * Math.exp etaSh
                                        val xOff = idx * p
                                      in
                                        wD := !wD + w;
                                        etaDSh := !etaDSh + w * etaSh;
                                        dS0 := !dS0 + r;
                                        if wantGradHess then
                                          let
                                            fun upd a =
                                              if a >= p then ()
                                              else
                                                let
                                                  val xa = RealVector.sub (xv, xOff + a)
                                                  val rxa = r * xa
                                                  fun upd2 b =
                                                    if b >= p then ()
                                                    else
                                                      let val dst = a * p + b
                                                      in
                                                        RealArray.update (dW2, dst, RealArray.sub (dW2, dst) + rxa * RealVector.sub (xv, xOff + b));
                                                        upd2 (b + 1)
                                                      end
                                                in
                                                  RealArray.update (xDead, a, RealArray.sub (xDead, a) + w * xa);
                                                  RealArray.update (dW1, a, RealArray.sub (dW1, a) + rxa);
                                                  upd2 0; upd (a + 1)
                                                end
                                          in
                                            upd 0
                                          end
                                        else ();
                                        accDead (u + 1)
                                      end
                                  val () = accDead 0
                                  val sv0 = !survS0
                                  val dS0v = !dS0
                                  val s0Tot = sv0 + dS0v
                                in
                                  if s0Tot > 0.0 then
                                    case tieMethod of
                                      TieBreslow =>
                                        let
                                          val wDv = !wD
                                          val () = llRef := !llRef + !etaDSh - wDv * Math.ln s0Tot
                                        in
                                          if wantGradHess then
                                            let
                                              val xBar = RealVector.tabulate (p, fn a => (RealArray.sub (survS1, a) + RealArray.sub (dW1, a)) / s0Tot)
                                              fun upd a =
                                                if a >= p then ()
                                                else
                                                  let
                                                    val xa = RealVector.sub (xBar, a)
                                                    val () = RealArray.update (gArr, a, RealArray.sub (gArr, a) + RealArray.sub (xDead, a) - wDv * xa)
                                                    fun upd2 b =
                                                      if b >= p then ()
                                                      else
                                                        let val dst = a * p + b
                                                        in
                                                          RealArray.update (hArr, dst, RealArray.sub (hArr, dst) + wDv * ((RealArray.sub (survS2, dst) + RealArray.sub (dW2, dst)) / s0Tot - xa * RealVector.sub (xBar, b)));
                                                          upd2 (b + 1)
                                                        end
                                                  in
                                                    upd2 0; upd (a + 1)
                                                  end
                                            in
                                              upd 0
                                            end
                                          else ()
                                        end
                                    | _ => (* TieEfron or TieExact with mJ = 1 *)
                                        let
                                          val wAvg = !wD / Real.fromInt mJ
                                          fun ef ell =
                                            if ell >= mJ then ()
                                            else
                                              let
                                                val oneMinusC = Real.fromInt (mJ - ell) / Real.fromInt mJ
                                                val a0 = sv0 + oneMinusC * dS0v
                                                val () = llRef := !llRef - wAvg * Math.ln a0
                                              in
                                                if wantGradHess then
                                                  let
                                                    val xBar = RealVector.tabulate (p, fn a =>
                                                      (RealArray.sub (survS1, a) + oneMinusC * RealArray.sub (dW1, a)) / a0)
                                                    fun upd a =
                                                      if a >= p then ()
                                                      else
                                                        let
                                                          val xa = RealVector.sub (xBar, a)
                                                          val () = RealArray.update (gArr, a, RealArray.sub (gArr, a) - wAvg * xa)
                                                          fun upd2 b =
                                                            if b >= p then ()
                                                            else
                                                              let
                                                                val dst = a * p + b
                                                                val c2 = RealArray.sub (survS2, dst) + oneMinusC * RealArray.sub (dW2, dst)
                                                              in
                                                                RealArray.update (hArr, dst, RealArray.sub (hArr, dst) + wAvg * (c2 / a0 - xa * RealVector.sub (xBar, b)));
                                                                upd2 (b + 1)
                                                              end
                                                        in
                                                          upd2 0; upd (a + 1)
                                                        end
                                                  in
                                                    upd 0
                                                  end
                                                else ();
                                                ef (ell + 1)
                                              end
                                        in
                                          llRef := !llRef + !etaDSh;
                                          if wantGradHess then
                                            let fun addD a = if a >= p then () else (RealArray.update (gArr, a, RealArray.sub (gArr, a) + RealArray.sub (xDead, a)); addD (a + 1))
                                            in addD 0 end
                                          else ();
                                          ef 0
                                        end
                                  else ()
                                end;
                              procGroup (gIdx + 1)
                            end
                      in
                        procGroup 0
                      end
                  in
                    case (startVecOpt, tieMethod) of
                      (NONE, TieBreslow) => useBackwardSweep ()
                    | (NONE, TieEfron) => useBackwardSweep ()
                    | _ => useExplicitRiskSets ()
                  end

                val _ =
                  let fun loop s = if s >= strCount then () else (procStratum s; loop (s + 1))
                  in loop 0 end

                val pen =
                  if ridge > 0.0 then
                    let
                      fun ss (j, acc) =
                        if j >= p then acc
                        else let val b = RealVector.sub (beta, j) in ss (j + 1, acc + b * b) end
                    in
                      0.5 * ridge * ss (0, 0.0)
                    end
                  else 0.0
                val () =
                  if wantGradHess andalso ridge > 0.0 then
                    let
                      fun addR j =
                        if j >= p then ()
                        else
                          (RealArray.update (gArr, j, RealArray.sub (gArr, j) - ridge * RealVector.sub (beta, j));
                           RealArray.update (hArr, j * p + j, RealArray.sub (hArr, j * p + j) + ridge);
                           addR (j + 1))
                    in
                      addR 0
                    end
                  else ()
              in
                (!llRef - pen, RealArray.vector gArr, RealArray.vector hArr)
              end
          end

        (* Null model evaluation at beta = 0 *)
        val zeroBeta = RealVector.tabulate (p, fn _ => 0.0)
        val (nullLogLik, g0, h0) = evalCox (zeroBeta, true)
        val (scoreStat, _) = symQuadForm (p, h0, g0)

        (* Newton-Raphson with step-halving *)
        fun nrLoop (iter, beta, ll, g, h) =
          let
            val gNorm = infNormVec g
          in
            if gNorm <= tol then
              (beta, ll, g, h, iter, true)
            else if iter >= maxIter then
              (beta, ll, g, h, iter, false)
            else
              let
                val (step, _, _, _) = solveSymPsdSystem (p, h, g)
                fun lineSearch (halve, stepSize) =
                  if halve > 30 then NONE
                  else
                    let
                      val betaNew = RealVector.tabulate (p, fn j =>
                        RealVector.sub (beta, j) + stepSize * RealVector.sub (step, j))
                      val (llNew, _, _) = evalCox (betaNew, false)
                    in
                      if Real.isFinite llNew andalso llNew >= ll - 1.0e~12 * (1.0 + Real.abs ll) then
                        SOME (betaNew, llNew)
                      else lineSearch (halve + 1, 0.5 * stepSize)
                    end
                val (betaNext, llNext) =
                  case lineSearch (0, 1.0) of
                    SOME pair => pair
                  | NONE =>
                      (* Steepest ascent fallback *)
                      let
                        fun gradSearch (halve, ss) =
                          if halve > 30 then (beta, ll)
                          else
                            let
                              val bTry = RealVector.tabulate (p, fn j =>
                                RealVector.sub (beta, j) + ss * RealVector.sub (g, j))
                              val (llTry, _, _) = evalCox (bTry, false)
                            in
                              if Real.isFinite llTry andalso llTry > ll then (bTry, llTry)
                              else gradSearch (halve + 1, 0.5 * ss)
                            end
                      in
                        gradSearch (0, 1.0 / Real.max (1.0, gNorm))
                      end
                val stepDiff =
                  let
                    fun md (j, m) =
                      if j >= p then m
                      else md (j + 1, Real.max (m, Real.abs (RealVector.sub (betaNext, j) - RealVector.sub (beta, j))))
                  in
                    md (0, 0.0)
                  end
                val (llFin, gFin, hFin) = evalCox (betaNext, true)
              in
                if infNormVec gFin <= tol then
                  (betaNext, llFin, gFin, hFin, iter + 1, true)
                else if stepDiff <= 1.0e~14 * (1.0 + infNormVec betaNext) andalso infNormVec gFin <= 1.0e~6 then
                  (betaNext, llFin, gFin, hFin, iter + 1, true)
                else
                  nrLoop (iter + 1, betaNext, llFin, gFin, hFin)
              end
          end

        val (betaHat, logLikHat, gHat, hHat, iters, converged) = nrLoop (0, zeroBeta, nullLogLik, g0, h0)
        val gNormHat = infNormVec gHat
        val (_, modelCov, rank, aliased) = solveSymPsdSystem (p, hHat, gHat)

        (* Compute linear predictors, Breslow/Efron/Exact cumulative hazard, residuals & event-time info matrices *)
        val lpVec = RealVector.tabulate (n, fn i =>
          let
            val xOff = i * p
            fun dot (j, acc) =
              if j >= p then acc else dot (j + 1, acc + RealVector.sub (xv, xOff + j) * RealVector.sub (betaHat, j))
          in
            dot (0, RealVector.sub (offVec, i))
          end)

        (* Accumulate residuals and baseline hazards across strata *)
        val martArr = RealArray.array (n, 0.0)
        val scoreArr = RealArray.array (n * p, 0.0)
        val baseStrListRef = ref ([] : int list)
        val baseTimeListRef = ref ([] : real list)
        val baseHazListRef = ref ([] : real list)
        val schListRef = ref ([] : RealVector.vector list)
        val evTimeListRef = ref ([] : real list)
        val evStrListRef = ref ([] : int list)
        val evWeightListRef = ref ([] : real list)
        val infoListRef = ref ([] : RealVector.vector list)

        fun computeDiagnosticsStratum s =
          let
            val ord = Vector.sub (strataSorted, s)
            val ns = Vector.length ord
            val evGroups = Vector.sub (strataEventGroups, s)
            val ne = Vector.length evGroups
            val cumH = ref 0.0
            val groupShifts = RealArray.array (ne, 0.0)
            val hazardStepsSh = RealArray.array (ne, 0.0)
            val hazardEventStepsSh = RealArray.array (ne, 0.0)
            val xBarEvents = Array.array (ne, zeroBeta)
            val xBarEventDeaths = Array.array (ne, zeroBeta)
            val xBarSchEvents = Array.array (ne, zeroBeta)

            fun procGroup gIdx =
              if gIdx >= ne then ()
              else
                let
                  val {t = tCur, stopStartPos, deaths} = Vector.sub (evGroups, gIdx)
                  val mJ = Vector.length deaths
                  val riskList =
                    let
                      fun collect (q, acc) =
                        if q >= ns then List.rev acc
                        else
                          let val idx = Vector.sub (ord, q)
                          in
                            case startVecOpt of
                              NONE => collect (q + 1, idx :: acc)
                            | SOME sv =>
                                if RealVector.sub (sv, idx) < tCur then collect (q + 1, idx :: acc)
                                else collect (q + 1, acc)
                          end
                    in
                      collect (stopStartPos, [])
                    end
                  val shift =
                    List.foldl (fn (idx, mx) => Real.max (mx, RealVector.sub (lpVec, idx)))
                      Real.negInf riskList
                  val () = RealArray.update (groupShifts, gIdx, shift)
                  val survS0 = ref 0.0
                  val survS1 = RealArray.array (p, 0.0)
                  val survS2 = RealArray.array (p * p, 0.0)
                  fun accR [] = ()
                    | accR (idx :: rest) =
                        if Real.== (RealVector.sub (tv, idx), tCur) andalso Vector.sub (ev, idx) = 1 then
                          accR rest
                        else
                          let
                            val r = RealVector.sub (wv, idx) * Math.exp (RealVector.sub (lpVec, idx) - shift)
                            val xOff = idx * p
                            val () = survS0 := !survS0 + r
                            fun u a =
                              if a >= p then ()
                              else
                                let
                                  val rxa = r * RealVector.sub (xv, xOff + a)
                                  fun u2 b =
                                    if b >= p then ()
                                    else (RealArray.update (survS2, a * p + b, RealArray.sub (survS2, a * p + b) + rxa * RealVector.sub (xv, xOff + b)); u2 (b + 1))
                                in
                                  RealArray.update (survS1, a, RealArray.sub (survS1, a) + rxa);
                                  u2 0; u (a + 1)
                                end
                          in
                            u 0; accR rest
                          end
                  val () = accR riskList
                  val dS0 = ref 0.0
                  val dW1 = RealArray.array (p, 0.0)
                  val dW2 = RealArray.array (p * p, 0.0)
                  val wD = ref 0.0
                  fun accD u =
                    if u >= mJ then ()
                    else
                      let
                        val idx = Vector.sub (deaths, u)
                        val w = RealVector.sub (wv, idx)
                        val r = w * Math.exp (RealVector.sub (lpVec, idx) - shift)
                        val xOff = idx * p
                        val () = wD := !wD + w
                        val () = dS0 := !dS0 + r
                        fun upd a =
                          if a >= p then ()
                          else
                            let
                              val rxa = r * RealVector.sub (xv, xOff + a)
                              fun upd2 b =
                                if b >= p then ()
                                else (RealArray.update (dW2, a * p + b, RealArray.sub (dW2, a * p + b) + rxa * RealVector.sub (xv, xOff + b)); upd2 (b + 1))
                            in
                              RealArray.update (dW1, a, RealArray.sub (dW1, a) + rxa);
                              upd2 0; upd (a + 1)
                            end
                      in
                        upd 0; accD (u + 1)
                      end
                  val () = accD 0

                  val sv0 = !survS0
                  val dS0v = !dS0
                  val s0v = sv0 + dS0v
                  val wDv = !wD
                  val xBarBreslow = RealVector.tabulate (p, fn a =>
                    if s0v > 0.0 then (RealArray.sub (survS1, a) + RealArray.sub (dW1, a)) / s0v else 0.0)
                  val (dH, dHEv, xBarSch, infoMat) =
                    if s0v <= 0.0 then
                      (0.0, 0.0, xBarBreslow, RealVector.tabulate (p * p, fn _ => 0.0))
                    else if tieMethod = TieExact andalso mJ > 1 then
                      let
                        val (_, xBarSum, covSum) = exactTieLogLikGradHess (p, mJ, Vector.fromList riskList, deaths, lpVec, xv)
                        val invMj = 1.0 / Real.fromInt mJ
                        val xBarEx = RealVector.map (fn v => v * invMj) xBarSum
                        val infEx = RealVector.map (fn v => v * invMj) covSum
                        val dh = wDv / s0v
                        val () = Array.update (xBarEvents, gIdx, xBarBreslow)
                        val () = Array.update (xBarEventDeaths, gIdx, xBarBreslow)
                        val () = Array.update (xBarSchEvents, gIdx, xBarEx)
                      in
                        (dh, dh, xBarEx, infEx)
                      end
                    else if tieMethod = TieEfron andalso mJ > 1 then
                      let
                        val wAvg = wDv / Real.fromInt mJ
                        val dhAcc = ref 0.0
                        val dhEvAcc = ref 0.0
                        val xbAcc = RealArray.array (p, 0.0)
                        val xbevAcc = RealArray.array (p, 0.0)
                        val infAcc = RealArray.array (p * p, 0.0)
                        val sXb = RealArray.array (p, 0.0)
                        val invMj = 1.0 / Real.fromInt mJ
                        fun ef ell =
                          if ell >= mJ then ()
                          else
                            let
                              val oneMinusC = Real.fromInt (mJ - ell) * invMj
                              val a0 = sv0 + oneMinusC * dS0v
                              val stepH = wAvg / a0
                              val stepHEv = wAvg * oneMinusC / a0
                              val xb = RealVector.tabulate (p, fn a => (RealArray.sub (survS1, a) + oneMinusC * RealArray.sub (dW1, a)) / a0)
                              fun u a =
                                if a >= p then ()
                                else
                                  let
                                    val xba = RealVector.sub (xb, a)
                                    val () = RealArray.update (xbAcc, a, RealArray.sub (xbAcc, a) + stepH * xba)
                                    val () = RealArray.update (xbevAcc, a, RealArray.sub (xbevAcc, a) + stepHEv * xba)
                                    val () = RealArray.update (sXb, a, RealArray.sub (sXb, a) + xba * invMj)
                                    fun u2 b =
                                      if b >= p then ()
                                      else
                                        let
                                          val c2 = RealArray.sub (survS2, a * p + b) + oneMinusC * RealArray.sub (dW2, a * p + b)
                                          val vab = c2 / a0 - xba * RealVector.sub (xb, b)
                                        in
                                          RealArray.update (infAcc, a * p + b, RealArray.sub (infAcc, a * p + b) + vab * invMj);
                                          u2 (b + 1)
                                        end
                                  in
                                    u2 0; u (a + 1)
                                  end
                            in
                              dhAcc := !dhAcc + stepH;
                              dhEvAcc := !dhEvAcc + stepHEv;
                              u 0;
                              ef (ell + 1)
                            end
                        val () = ef 0
                        val xBarAtDeath = RealVector.tabulate (p, fn a =>
                          if !dhAcc > 0.0 then RealArray.sub (xbAcc, a) / !dhAcc else 0.0)
                        val () = Array.update (xBarEvents, gIdx, xBarAtDeath)
                        val xBarSchVal = RealArray.vector sXb
                        val () = Array.update (xBarSchEvents, gIdx, xBarSchVal)
                        val xBarForEvent = RealVector.tabulate (p, fn a =>
                          if !dhEvAcc > 0.0 then RealArray.sub (xbevAcc, a) / !dhEvAcc else 0.0)
                        val () = Array.update (xBarEventDeaths, gIdx, xBarForEvent)
                      in
                        (!dhAcc, !dhEvAcc, xBarSchVal, RealArray.vector infAcc)
                      end
                    else
                      let
                        val dh = wDv / s0v
                        val infM = RealVector.tabulate (p * p, fn idx =>
                          let val a = idx div p val b = idx mod p
                          in (RealArray.sub (survS2, idx) + RealArray.sub (dW2, idx)) / s0v - RealVector.sub (xBarBreslow, a) * RealVector.sub (xBarBreslow, b) end)
                        val () = Array.update (xBarEvents, gIdx, xBarBreslow)
                        val () = Array.update (xBarEventDeaths, gIdx, xBarBreslow)
                        val () = Array.update (xBarSchEvents, gIdx, xBarBreslow)
                      in
                        (dh, dh, xBarBreslow, infM)
                      end
                  val () = RealArray.update (hazardStepsSh, gIdx, dH)
                  val () = RealArray.update (hazardEventStepsSh, gIdx, dHEv)
                  val baseJump =
                    if s0v > 0.0 then
                      let val arg = ~shift
                      in if arg > 700.0 then Real.posInf else (wDv / s0v) * Math.exp arg end
                    else 0.0
                  val () = cumH := !cumH + baseJump
                  val () = baseStrListRef := s :: !baseStrListRef
                  val () = baseTimeListRef := tCur :: !baseTimeListRef
                  val () = baseHazListRef := !cumH :: !baseHazListRef
                  (* Record Schoenfeld residuals for each death at tCur *)
                  fun recDeaths u =
                    if u >= mJ then ()
                    else
                      let
                        val idx = Vector.sub (deaths, u)
                        val xOff = idx * p
                        val sch = RealVector.tabulate (p, fn a =>
                          RealVector.sub (xv, xOff + a) - RealVector.sub (xBarSch, a))
                      in
                        schListRef := sch :: !schListRef;
                        evTimeListRef := tCur :: !evTimeListRef;
                        evStrListRef := s :: !evStrListRef;
                        evWeightListRef := RealVector.sub (wv, idx) :: !evWeightListRef;
                        infoListRef := infoMat :: !infoListRef;
                        recDeaths (u + 1)
                      end
                in
                  recDeaths 0;
                  procGroup (gIdx + 1)
                end

            val () = procGroup 0

            (* Binary search helpers on sorted event group times *)
            fun lowerBoundG (tVal : real) : int =
              let
                fun bs (lo, hi) =
                  if lo >= hi then lo
                  else
                    let val mid = lo + (hi - lo) div 2
                    in
                      if #t (Vector.sub (evGroups, mid)) < tVal then bs (mid + 1, hi)
                      else bs (lo, mid)
                    end
              in bs (0, ne) end

            fun upperBoundG (tVal : real) : int =
              let
                fun bs (lo, hi) =
                  if lo >= hi then lo
                  else
                    let val mid = lo + (hi - lo) div 2
                    in
                      if #t (Vector.sub (evGroups, mid)) <= tVal then bs (mid + 1, hi)
                      else bs (lo, mid)
                    end
              in bs (0, ne) end

            (* Check lp range in stratum to choose O((n+ne)*p) prefix sums vs extreme-range shifted scan *)
            val (minLp, maxLp) =
              let
                fun scan (pos, mn, mx) =
                  if pos >= ns then (mn, mx)
                  else
                    let val v = RealVector.sub (lpVec, Vector.sub (ord, pos))
                    in scan (pos + 1, Real.min (mn, v), Real.max (mx, v)) end
              in scan (0, Real.posInf, Real.negInf) end

            val () =
              if ne = 0 orelse maxLp - minLp <= 600.0 then
                let
                  val strShift = if ns > 0 then maxLp else 0.0
                  val prefH = RealArray.array (ne + 1, 0.0)
                  val prefHX = RealArray.array ((ne + 1) * p, 0.0)
                  fun buildPref gIdx =
                    if gIdx >= ne then ()
                    else
                      let
                        val dhRel = RealArray.sub (hazardStepsSh, gIdx) * Math.exp (strShift - RealArray.sub (groupShifts, gIdx))
                        val xb = Array.sub (xBarEvents, gIdx)
                        val () = RealArray.update (prefH, gIdx + 1, RealArray.sub (prefH, gIdx) + dhRel)
                        fun updA a =
                          if a >= p then ()
                          else
                            (RealArray.update (prefHX, (gIdx + 1) * p + a,
                               RealArray.sub (prefHX, gIdx * p + a) + dhRel * RealVector.sub (xb, a));
                             updA (a + 1))
                      in
                        updA 0; buildPref (gIdx + 1)
                      end
                  val () = buildPref 0

                  fun procSub pos =
                    if pos >= ns then ()
                    else
                      let
                        val idx = Vector.sub (ord, pos)
                        val tStop = RealVector.sub (tv, idx)
                        val isEv = Vector.sub (ev, idx) = 1
                        val d = if isEv then 1.0 else 0.0
                        val eLpRel = Math.exp (RealVector.sub (lpVec, idx) - strShift)
                        val xOff = idx * p
                        val gStart =
                          case startVecOpt of
                            NONE => 0
                          | SOME sv => upperBoundG (RealVector.sub (sv, idx))
                        val gAtStop = lowerBoundG tStop
                        val hBefore =
                          if gAtStop > gStart then RealArray.sub (prefH, gAtStop) - RealArray.sub (prefH, gStart)
                          else 0.0
                        val hasStopGroup =
                          gAtStop < ne andalso gAtStop >= gStart
                          andalso Real.== (#t (Vector.sub (evGroups, gAtStop)), tStop)
                        val dhStop =
                          if hasStopGroup then
                            let
                              val rawDh = if isEv then RealArray.sub (hazardEventStepsSh, gAtStop) else RealArray.sub (hazardStepsSh, gAtStop)
                            in rawDh * Math.exp (strShift - RealArray.sub (groupShifts, gAtStop)) end
                          else 0.0
                        val xbStopRisk =
                          if hasStopGroup then
                            (if isEv then Array.sub (xBarEventDeaths, gAtStop) else Array.sub (xBarEvents, gAtStop))
                          else zeroBeta
                        val mart = d - eLpRel * (hBefore + dhStop)
                        val () = RealArray.update (martArr, idx, mart)
                        val xbStopSch = if isEv andalso hasStopGroup then Array.sub (xBarSchEvents, gAtStop) else zeroBeta
                        fun fillSc a =
                          if a >= p then ()
                          else
                            let
                              val xa = RealVector.sub (xv, xOff + a)
                              val hxBefore =
                                if gAtStop > gStart then
                                  RealArray.sub (prefHX, gAtStop * p + a) - RealArray.sub (prefHX, gStart * p + a)
                                else 0.0
                              val scBefore = xa * hBefore - hxBefore
                              val scAt = if hasStopGroup then dhStop * (xa - RealVector.sub (xbStopRisk, a)) else 0.0
                              val sc =
                                if isEv then (xa - RealVector.sub (xbStopSch, a)) - eLpRel * (scBefore + scAt)
                                else ~(eLpRel * (scBefore + scAt))
                            in
                              RealArray.update (scoreArr, xOff + a, sc);
                              fillSc (a + 1)
                            end
                      in
                        fillSc 0;
                        procSub (pos + 1)
                      end
                in
                  procSub 0
                end
              else
                let
                  fun procSub pos =
                    if pos >= ns then ()
                    else
                      let
                        val idx = Vector.sub (ord, pos)
                        val tStop = RealVector.sub (tv, idx)
                        val isEv = Vector.sub (ev, idx) = 1
                        val d = if isEv then 1.0 else 0.0
                        val lpI = RealVector.sub (lpVec, idx)
                        val xOff = idx * p
                        val gStart =
                          case startVecOpt of
                            NONE => 0
                          | SOME sv => upperBoundG (RealVector.sub (sv, idx))
                        val gEnd = upperBoundG tStop
                        val hSum = ref 0.0
                        val scSum = RealArray.array (p, 0.0)
                        fun loopG gIdx =
                          if gIdx >= gEnd then ()
                          else
                            let
                              val tj = #t (Vector.sub (evGroups, gIdx))
                              val atStopEvent = Real.== (tj, tStop) andalso isEv
                              val scale = Math.exp (lpI - RealArray.sub (groupShifts, gIdx))
                              val dh = scale * (if atStopEvent then RealArray.sub (hazardEventStepsSh, gIdx) else RealArray.sub (hazardStepsSh, gIdx))
                              val xb = if atStopEvent then Array.sub (xBarEventDeaths, gIdx) else Array.sub (xBarEvents, gIdx)
                              val () = hSum := !hSum + dh
                              fun u a =
                                if a >= p then ()
                                else (RealArray.update (scSum, a, RealArray.sub (scSum, a) + dh * (RealVector.sub (xv, xOff + a) - RealVector.sub (xb, a))); u (a + 1))
                            in
                              u 0; loopG (gIdx + 1)
                            end
                        val () = loopG gStart
                        val () = RealArray.update (martArr, idx, d - !hSum)
                        val gAtStop = lowerBoundG tStop
                        val hasStop = gAtStop < ne andalso Real.== (#t (Vector.sub (evGroups, gAtStop)), tStop)
                        val xbStopSch = if isEv andalso hasStop then Array.sub (xBarSchEvents, gAtStop) else zeroBeta
                        fun fillSc a =
                          if a >= p then ()
                          else
                            let
                              val sc =
                                if isEv then (RealVector.sub (xv, xOff + a) - RealVector.sub (xbStopSch, a)) - RealArray.sub (scSum, a)
                                else ~(RealArray.sub (scSum, a))
                            in
                              RealArray.update (scoreArr, xOff + a, sc);
                              fillSc (a + 1)
                            end
                      in
                        fillSc 0;
                        procSub (pos + 1)
                      end
                in
                  procSub 0
                end
          in
            ()
          end

        val _ =
          let fun loop s = if s >= strCount then () else (computeDiagnosticsStratum s; loop (s + 1))
          in loop 0 end

        val martVec = RealArray.vector martArr
        val devVec = RealVector.tabulate (n, fn i =>
          let
            val m = RealVector.sub (martVec, i)
            val d = Real.fromInt (Vector.sub (ev, i))
          in
            if Real.abs m <= 1.0e~15 then 0.0
            else
              let
                val dm = Real.max (1.0e~300, d - m)
                val inner = ~2.0 * (m + (if d > 0.0 then d * Math.ln dm else 0.0))
                val mag = Math.sqrt (Real.max (0.0, inner))
              in
                if m < 0.0 then ~mag else mag
              end
          end)

        (* Robust Lin-Wei / clustered sandwich covariance *)
        val cov =
          if not robust andalso not (Option.isSome clusterOpt) then modelCov
          else
            let
              val (nClust, clIdx) =
                case clusterOpt of
                  SOME (nc, ci) => (nc, ci)
                | NONE => (n, Vector.tabulate (n, fn i => i))
              val clScores = RealArray.array (nClust * p, 0.0)
              val () =
                let
                  fun acc i =
                    if i >= n then ()
                    else
                      let
                        val c = Vector.sub (clIdx, i)
                        val w = RealVector.sub (wv, i)
                        fun u j =
                          if j >= p then ()
                          else
                            let val dst = c * p + j
                            in
                              RealArray.update (clScores, dst, RealArray.sub (clScores, dst) + w * RealArray.sub (scoreArr, i * p + j));
                              u (j + 1)
                            end
                      in
                        u 0; acc (i + 1)
                      end
                in
                  acc 0
                end
              val meat = RealArray.array (p * p, 0.0)
              val () =
                let
                  fun accC c =
                    if c >= nClust then ()
                    else
                      let
                        val off = c * p
                        fun u1 a =
                          if a >= p then ()
                          else
                            let
                              val va = RealArray.sub (clScores, off + a)
                              fun u2 b =
                                if b >= p then ()
                                else (RealArray.update (meat, a * p + b, RealArray.sub (meat, a * p + b) + va * RealArray.sub (clScores, off + b)); u2 (b + 1))
                            in
                              u2 0; u1 (a + 1)
                            end
                      in
                        u1 0; accC (c + 1)
                      end
                in
                  accC 0
                end
              val mMat = T.fromRealVector ([p, p], RealArray.vector meat)
              val vMat = T.fromRealVector ([p, p], modelCov)
              val sand = Blas.matmul (vMat, Blas.matmul (mMat, vMat))
            in
              T.toRealVector sand
            end

        val schVec = Vector.fromList (List.rev (!schListRef))
        val nEvRows = Vector.length schVec
        val schFlat = RealVector.tabulate (nEvRows * p, fn idx =>
          RealVector.sub (Vector.sub (schVec, idx div p), idx mod p))
        val totEvW =
          let fun s ([], a) = a | s (w :: ws, a) = s (ws, a + w)
          in s (!evWeightListRef, 0.0) end
        val scaledSchFlat = RealVector.tabulate (nEvRows * p, fn idx =>
          let
            val row = idx div p
            val a = idx mod p
            val sVec = Vector.sub (schVec, row)
            fun dot (b, acc) =
              if b >= p then acc
              else dot (b + 1, acc + RealVector.sub (modelCov, a * p + b) * RealVector.sub (sVec, b))
          in
            RealVector.sub (betaHat, a) + totEvW * dot (0, 0.0)
          end)
        val infoFlat =
          let
            val infoVec = Vector.fromList (List.rev (!infoListRef))
          in
            RealVector.tabulate (nEvRows * p * p, fn idx =>
              let val row = idx div (p * p) val rem = idx mod (p * p)
              in RealVector.sub (Vector.sub (infoVec, row), rem) end)
          end

        val lrtStat = Real.max (0.0, 2.0 * (logLikHat - nullLogLik))
        val lrtP = chiSqUpperP (lrtStat, rank)
        val scoreP = chiSqUpperP (scoreStat, rank)
        val (waldStat, waldDf) = symQuadForm (p, cov, betaHat)
        val waldP = chiSqUpperP (waldStat, waldDf)
        val (concVal, concSeVal) =
          let val cr = concordanceCore (n, tv, ev, lpVec, strIdx, strCount, wv, HarrellC)
          in (#cIndex cr, #se cr) end
          handle StatsError.Error {code = StatsError.InsufficientData, ...} => (0.5, 0.0)
      in
        {
          n = n,
          p = p,
          nEvents = nEvents,
          rank = rank,
          featureNames = fNames,
          beta = betaHat,
          aliased = aliased,
          cov = cov,
          modelCov = modelCov,
          alpha = alpha,
          logLik = logLikHat,
          nullLogLik = nullLogLik,
          lrtStat = lrtStat,
          lrtPValue = lrtP,
          scoreStat = scoreStat,
          scorePValue = scoreP,
          waldStat = waldStat,
          waldPValue = waldP,
          concordanceVal = concVal,
          concordanceSeVal = concSeVal,
          scoreNorm = gNormHat,
          iterations = iters,
          converged = converged,
          tieMethod = tieMethod,
          ridge = ridge,
          time = tv,
          startTime = startVecOpt,
          event = ev,
          strata = strIdx,
          offset = offVec,
          weights = wv,
          xRaw = xvRaw,
          xMeans = xMeans,
          lp = lpVec,
          martingale = martVec,
          deviance = devVec,
          scoreRes = RealArray.vector scoreArr,
          schoenfeld = schFlat,
          scaledSchoenfeld = scaledSchFlat,
          eventTimes = RealVector.fromList (List.rev (!evTimeListRef)),
          eventStrata = Vector.fromList (List.rev (!evStrListRef)),
          eventWeights = RealVector.fromList (List.rev (!evWeightListRef)),
          infoMatsAtEvents = infoFlat,
          baseStrata = Vector.fromList (List.rev (!baseStrListRef)),
          baseTimes = RealVector.fromList (List.rev (!baseTimeListRef)),
          baseCumHaz = RealVector.fromList (List.rev (!baseHazListRef))
        }
      end)

  fun coxCoefTable (fit : cox_fit) : Regression.coef_row vector =
    buildCoefTable (#p fit, #featureNames fit, #beta fit, #cov fit, #aliased fit, #alpha fit)

  fun coxParams (fit : cox_fit) : T.f64 =
    T.fromRealVector ([#p fit], #beta fit)

  fun coxCovParams (fit : cox_fit) : T.f64 =
    T.fromRealVector ([#p fit, #p fit], #cov fit)

  fun coxSummary (fit : cox_fit) =
    {
      n = #n fit,
      nEvents = #nEvents fit,
      rank = #rank fit,
      logLik = #logLik fit,
      nullLogLik = #nullLogLik fit,
      lrtStat = #lrtStat fit,
      lrtPValue = #lrtPValue fit,
      scoreStat = #scoreStat fit,
      scorePValue = #scorePValue fit,
      waldStat = #waldStat fit,
      waldPValue = #waldPValue fit,
      concordance = #concordanceVal fit,
      concordanceSe = #concordanceSeVal fit,
      scoreNorm = #scoreNorm fit,
      iterations = #iterations fit,
      converged = #converged fit
    }

  fun coxLinearPredictors (fit : cox_fit) : T.f64 =
    T.fromRealVector ([#n fit], #lp fit)

  fun coxPredict (fit : cox_fit) {xNew, offsetNew} =
    translateBoundary (fn () =>
      let
        val p = #p fit
        val (nNew, xvNew) =
          case T.shape xNew of
            [r, c] =>
              if r <= 0 then StatsError.fail (StatsError.EmptyData, "xNew must be non-empty")
              else if c <> p then StatsError.fail (StatsError.ShapeMismatch, "xNew column count must match fitted p")
              else if r > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "xNew exceeds maxSamples")
              else
                let val v = T.toRealVector xNew
                in checkFiniteVec ("xNew", v); (r, v) end
          | _ => StatsError.fail (StatsError.ShapeMismatch, "xNew must be a 2-D [nNew, p] tensor")
        val offNew =
          case offsetNew of
            NONE => RealVector.tabulate (nNew, fn _ => 0.0)
          | SOME ot => #2 (checkF64Vec1D ("offsetNew", SOME nNew, ot))
        val beta = #beta fit
        val xMeans = #xMeans fit
        val cov = #cov fit
        val lpArr = RealArray.array (nNew, 0.0)
        val riskArr = RealArray.array (nNew, 0.0)
        val seArr = RealArray.array (nNew, 0.0)
        fun loop i =
          if i >= nNew then ()
          else
            let
              val xOff = i * p
              fun dotB (j, acc) =
                if j >= p then acc
                else dotB (j + 1, acc + (RealVector.sub (xvNew, xOff + j) - RealVector.sub (xMeans, j)) * RealVector.sub (beta, j))
              val lp = dotB (0, RealVector.sub (offNew, i))
              fun quadV (a, acc) =
                if a >= p then acc
                else
                  let
                    val dxa = RealVector.sub (xvNew, xOff + a) - RealVector.sub (xMeans, a)
                    fun inner (b, s) =
                      if b >= p then s
                      else inner (b + 1, s + RealVector.sub (cov, a * p + b) * (RealVector.sub (xvNew, xOff + b) - RealVector.sub (xMeans, b)))
                  in
                    quadV (a + 1, acc + dxa * inner (0, 0.0))
                  end
              val se = Math.sqrt (Real.max (0.0, quadV (0, 0.0)))
            in
              RealArray.update (lpArr, i, lp);
              RealArray.update (riskArr, i, Math.exp lp);
              RealArray.update (seArr, i, se);
              loop (i + 1)
            end
        val () = loop 0
      in
        {
          linearPredictor = T.fromRealVector ([nNew], RealArray.vector lpArr),
          riskScore = T.fromRealVector ([nNew], RealArray.vector riskArr),
          se = T.fromRealVector ([nNew], RealArray.vector seArr)
        }
      end)

  fun coxResiduals (kind : cox_residual) (fit : cox_fit) : T.f64 =
    let
      val n = #n fit
      val p = #p fit
      val nEv = RealVector.length (#eventTimes fit)
    in
      case kind of
        Martingale => T.fromRealVector ([n], #martingale fit)
      | Deviance => T.fromRealVector ([n], #deviance fit)
      | Score => T.fromRealVector ([n, p], #scoreRes fit)
      | Schoenfeld => T.fromRealVector ([nEv, p], #schoenfeld fit)
      | ScaledSchoenfeld => T.fromRealVector ([nEv, p], #scaledSchoenfeld fit)
    end

  fun baselineHazard (fit : cox_fit) : baseline_hazard =
    let
      val m = RealVector.length (#baseTimes fit)
      val surv = RealVector.tabulate (m, fn i => Math.exp (~(RealVector.sub (#baseCumHaz fit, i))))
    in
      {
        strata = T.fromVector D.i64 ([m], Vector.map Int64.fromInt (#baseStrata fit)),
        times = T.fromRealVector ([m], #baseTimes fit),
        cumHazard = T.fromRealVector ([m], #baseCumHaz fit),
        survival = T.fromRealVector ([m], surv)
      }
    end

  fun coxZph {transform} (fit : cox_fit) : cox_zph_result =
    translateBoundary (fn () =>
      let
        val p = #p fit
        val evTimes = #eventTimes fit
        val m = RealVector.length evTimes
        val () =
          if m < 2 then
            StatsError.fail (StatsError.InsufficientData, "coxZph requires at least 2 events")
          else ()
        val n = #n fit
        val tv = #time fit
        val ev = #event fit
        val wv = #weights fit

        (* Compute transformed times g(t_j) *)
        val gRaw =
          case transform of
            ZphIdentity => evTimes
          | ZphLog =>
              RealVector.tabulate (m, fn j =>
                let val t = RealVector.sub (evTimes, j)
                in
                  if t <= 0.0 then StatsError.fail (StatsError.InvalidInput, "ZphLog requires positive event times")
                  else Math.ln t
                end)
          | ZphRank =>
              let
                val ord = sortIndices m (fn (i, j) => Real.compare (RealVector.sub (evTimes, i), RealVector.sub (evTimes, j)))
                val ranks = RealArray.array (m, 0.0)
                fun rLoop pos =
                  if pos >= m then ()
                  else
                    let
                      val tCur = RealVector.sub (evTimes, Vector.sub (ord, pos))
                      fun endPos q =
                        if q >= m then q
                        else if Real.== (RealVector.sub (evTimes, Vector.sub (ord, q)), tCur) then endPos (q + 1)
                        else q
                      val nxt = endPos (pos + 1)
                      val avgRank = 0.5 * Real.fromInt (pos + 1 + nxt)
                      fun fill q = if q >= nxt then () else (RealArray.update (ranks, Vector.sub (ord, q), avgRank); fill (q + 1))
                    in
                      fill pos; rLoop nxt
                    end
                val () = rLoop 0
              in
                RealArray.vector ranks
              end
          | ZphKm =>
              (* Pooled left-continuous 1 - S_KM(t-) evaluated at each event time *)
              let
                val km = kmAndNaCore (
                  T.fromRealVector ([n], tv),
                  T.fromVector D.i64 ([n], Vector.map Int64.fromInt ev),
                  NONE,
                  SOME (T.fromRealVector ([n], wv)),
                  0.95)
                val kmT = #times km
                val kmS = #survival km
                val kmM = RealVector.length kmT
                fun lookupKm t =
                  let
                    fun bs (lo, hi) =
                      if lo >= hi then lo
                      else
                        let val mid = lo + (hi - lo) div 2
                        in
                          if RealVector.sub (kmT, mid) < t then bs (mid + 1, hi)
                          else bs (lo, mid)
                        end
                    val pos = bs (0, kmM)
                    val sPrev = if pos = 0 then 1.0 else RealVector.sub (kmS, pos - 1)
                  in
                    1.0 - sPrev
                  end
              in
                RealVector.tabulate (m, fn j => lookupKm (RealVector.sub (evTimes, j)))
              end

        val evW = #eventWeights fit
        val wSum =
          let fun s (j, a) = if j >= m then a else s (j + 1, a + RealVector.sub (evW, j))
          in s (0, 0.0) end
        val gMean =
          let
            fun s (j, a) =
              if j >= m then a
              else s (j + 1, a + RealVector.sub (evW, j) * RealVector.sub (gRaw, j))
          in if wSum > 0.0 then s (0, 0.0) / wSum else 0.0 end
        val gCent = RealVector.tabulate (m, fn j => RealVector.sub (gRaw, j) - gMean)

        val sch = #schoenfeld fit
        val scaledSch = #scaledSchoenfeld fit
        val infoMats = #infoMatsAtEvents fit

        (* Grambsch-Therneau / survival 3.x score test:
           u = sum_j w_j g_j * s_j
           I_bb = sum_j w_j V_j, I_bt = sum_j w_j g_j V_j, I_tt = sum_j w_j g_j^2 V_j
           I_adj = I_tt - I_bt^T I_bb^{-1} I_bt *)
        val uVec = RealArray.array (p, 0.0)
        val ibb = RealArray.array (p * p, 0.0)
        val ibt = RealArray.array (p * p, 0.0)
        val itt = RealArray.array (p * p, 0.0)
        val () =
          let
            fun loop j =
              if j >= m then ()
              else
                let
                  val wj = RealVector.sub (evW, j)
                  val gj = RealVector.sub (gCent, j)
                  val wgj = wj * gj
                  val wgj2 = wgj * gj
                  val sOff = j * p
                  val iOff = j * p * p
                  fun updA a =
                    if a >= p then ()
                    else
                      let
                        val sa = RealVector.sub (sch, sOff + a)
                        val () = RealArray.update (uVec, a, RealArray.sub (uVec, a) + wgj * sa)
                        fun updB b =
                          if b >= p then ()
                          else
                            let
                              val dst = a * p + b
                              val vab = RealVector.sub (infoMats, iOff + dst)
                            in
                              RealArray.update (ibb, dst, RealArray.sub (ibb, dst) + wj * vab);
                              RealArray.update (ibt, dst, RealArray.sub (ibt, dst) + wgj * vab);
                              RealArray.update (itt, dst, RealArray.sub (itt, dst) + wgj2 * vab);
                              updB (b + 1)
                            end
                      in
                        updB 0; updA (a + 1)
                      end
                in
                  updA 0; loop (j + 1)
                end
          in
            loop 0
          end

        val ibtT = T.fromRealVector ([p, p], RealArray.vector ibt)
        val ittT = T.fromRealVector ([p, p], RealArray.vector itt)
        val (_, ibbInvFlat, _, _) = solveSymPsdSystem (p, RealArray.vector ibb, RealVector.tabulate (p, fn _ => 0.0))
        val ibbInvT = T.fromRealVector ([p, p], ibbInvFlat)
        val iAdjT = T.sub (ittT, Blas.matmul (T.transpose2d ibtT, Blas.matmul (ibbInvT, ibtT)))
        val iAdjFlat = T.toRealVector iAdjT
        val uFlat = RealArray.vector uVec

        (* Per-covariate weighted Pearson correlation between g_j and scaledSchoenfeld_{j, k} and chi2 *)
        val gNorm2 =
          let
            fun s (j, a) =
              if j >= m then a
              else let val g = RealVector.sub (gCent, j) in s (j + 1, a + RealVector.sub (evW, j) * g * g) end
          in s (0, 0.0) end
        val rows = Vector.tabulate (p, fn k =>
          let
            val sMean =
              let
                fun s (j, a) =
                  if j >= m then a
                  else s (j + 1, a + RealVector.sub (evW, j) * RealVector.sub (scaledSch, j * p + k))
              in if wSum > 0.0 then s (0, 0.0) / wSum else 0.0 end
            fun covSS (j, num, s2) =
              if j >= m then (num, s2)
              else
                let
                  val wj = RealVector.sub (evW, j)
                  val gj = RealVector.sub (gCent, j)
                  val sj = RealVector.sub (scaledSch, j * p + k) - sMean
                in
                  covSS (j + 1, num + wj * gj * sj, s2 + wj * sj * sj)
                end
            val (num, sNorm2) = covSS (0, 0.0, 0.0)
            val denom = Math.sqrt (Real.max (0.0, gNorm2 * sNorm2))
            val rho = if denom > 0.0 then num / denom else 0.0
            val uk = RealVector.sub (uFlat, k)
            val vkk = RealVector.sub (iAdjFlat, k * p + k)
            val chi = if vkk > 1.0e~15 then (uk * uk) / vkk else 0.0
            val pv = chiSqUpperP (chi, 1)
          in
            {
              name = Vector.sub (#featureNames fit, k),
              rho = rho,
              chisq = chi,
              df = 1,
              pValue = pv
            }
          end)

        val (gChi, gDf) = symQuadForm (p, iAdjFlat, uFlat)
        val gP = chiSqUpperP (gChi, gDf)
      in
        {
          rows = rows,
          global = {name = "GLOBAL", rho = 0.0, chisq = gChi, df = gDf, pValue = gP},
          eventTimes = T.fromRealVector ([m], evTimes),
          transformedTimes = T.fromRealVector ([m], gRaw),
          scaledSchoenfeld = T.fromRealVector ([m, p], scaledSch)
        }
      end)

  (* ---- 7. Fine-Gray (1999) Subdistribution Hazard Cox Model ---- *)

  fun fitFineGray {time, event, cause, x, strata, offset, featureNames, alpha, maxIter, tol} : fine_gray_fit =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val () = checkMaxIterAndTol (maxIter, tol)
        val () =
          if cause <= 0 then
            StatsError.fail (StatsError.InvalidInput, "cause must be a positive integer")
          else ()
        val (n, tv) = checkF64Vec1D ("time", NONE, time)
        val ev = checkCompEvent ("event", n, event)
        val (p, xvRaw, fNames) = checkDesign (x, n, featureNames)
        val offVec =
          case offset of
            NONE => RealVector.tabulate (n, fn _ => 0.0)
          | SOME ot => #2 (checkF64Vec1D ("offset", SOME n, ot))
        val (strCount, strIdx) =
          case strata of
            NONE => (1, Vector.tabulate (n, fn _ => 0))
          | SOME st =>
              let val (sLabels, sIdx) = factorizeI64 (checkI64Vec1D ("strata", n, st))
              in (Vector.length sLabels, sIdx) end

        val (nCause, nComp, nCens) =
          let
            fun cnt (i, c1, c2, c0) =
              if i >= n then (c1, c2, c0)
              else
                let val e = Vector.sub (ev, i)
                in
                  if e = cause then cnt (i + 1, c1 + 1, c2, c0)
                  else if e > 0 then cnt (i + 1, c1, c2 + 1, c0)
                  else cnt (i + 1, c1, c2, c0 + 1)
                end
          in
            cnt (0, 0, 0, 0)
          end
        val () =
          if nCause = 0 then
            StatsError.fail (StatsError.InsufficientData, "fitFineGray requires at least one target-cause failure")
          else ()

        val xMeans = RealVector.tabulate (p, fn j =>
          let fun s (i, acc) = if i >= n then acc else s (i + 1, acc + RealVector.sub (xvRaw, i * p + j))
          in s (0, 0.0) / Real.fromInt n end)
        val xv = RealVector.tabulate (n * p, fn idx =>
          RealVector.sub (xvRaw, idx) - RealVector.sub (xMeans, idx mod p))

        (* Partition by stratum, sorted ascending by time *)
        val strataSorted =
          let
            val buckets = Array.array (strCount, [] : int list)
            fun add i = if i >= n then () else (Array.update (buckets, Vector.sub (strIdx, i), i :: Array.sub (buckets, Vector.sub (strIdx, i))); add (i + 1))
            val () = add 0
          in
            Vector.tabulate (strCount, fn s =>
              Vector.fromList (mergeSort (fn (i, j) =>
                Real.compare (RealVector.sub (tv, i), RealVector.sub (tv, j))) (Array.sub (buckets, s))))
          end

        (* Compute censoring survival G(t-) within each stratum for IPCW weights *)
        val gMinus =
          let
            val gArr = RealArray.array (n, 1.0)
            fun procS s =
              let
                val ord = Vector.sub (strataSorted, s)
                val ns = Vector.length ord
                fun sweep (pos, risk, gVal) =
                  if pos >= ns then ()
                  else
                    let
                      val tCur = RealVector.sub (tv, Vector.sub (ord, pos))
                      fun consume (p, dc, exitCnt) =
                        if p >= ns then (p, dc, exitCnt)
                        else
                          let val idx = Vector.sub (ord, p)
                          in
                            if Real.== (RealVector.sub (tv, idx), tCur) then
                              (RealArray.update (gArr, idx, gVal);
                               consume (p + 1, if Vector.sub (ev, idx) = 0 then dc + 1 else dc, exitCnt + 1))
                            else (p, dc, exitCnt)
                          end
                      val (pos', dc, exitCnt) = consume (pos, 0, 0)
                      val gNew =
                        if dc <= 0 orelse risk <= 0 then gVal
                        else if dc >= risk then 0.0
                        else gVal * (1.0 - Real.fromInt dc / Real.fromInt risk)
                    in
                      sweep (pos', risk - exitCnt, gNew)
                    end
              in
                sweep (0, ns, 1.0)
              end
            val () =
              let fun l s = if s >= strCount then () else (procS s; l (s + 1))
              in l 0 end
          in
            RealArray.vector gArr
          end

        (* Pre-group cause-1 event times per stratum *)
        val strataEvents = Vector.tabulate (strCount, fn s =>
          let
            val ord = Vector.sub (strataSorted, s)
            val ns = Vector.length ord
            fun build (pos, acc) =
              if pos >= ns then Vector.fromList (List.rev acc)
              else
                let
                  val tCur = RealVector.sub (tv, Vector.sub (ord, pos))
                  fun consume (q, dIdxs, gSum) =
                    if q >= ns then (q, List.rev dIdxs, gSum)
                    else
                      let val idx = Vector.sub (ord, q)
                      in
                        if Real.== (RealVector.sub (tv, idx), tCur) then
                          if Vector.sub (ev, idx) = cause then
                            consume (q + 1, idx :: dIdxs, RealVector.sub (gMinus, idx))
                          else consume (q + 1, dIdxs, gSum)
                        else (q, List.rev dIdxs, gSum)
                      end
                  val (pos', dIdxs, gAtT) = consume (pos, [], 1.0)
                in
                  case dIdxs of
                    [] => build (pos', acc)
                  | _ => build (pos', {t = tCur, gAtT = gAtT, deaths = Vector.fromList dIdxs} :: acc)
                end
          in
            build (0, [])
          end)

        fun evalFineGray (beta : RealVector.vector, wantGradHess : bool) : real * RealVector.vector * RealVector.vector =
          let
            val etaArr = RealArray.array (n, 0.0)
            val overflowRef = ref false
            val _ =
              let
                fun comp i =
                  if i >= n then ()
                  else
                    let
                      val xOff = i * p
                      fun dot (j, a) = if j >= p then a else dot (j + 1, a + RealVector.sub (xv, xOff + j) * RealVector.sub (beta, j))
                      val e = dot (0, RealVector.sub (offVec, i))
                    in
                      if not (Real.isFinite e) then overflowRef := true
                      else RealArray.update (etaArr, i, e);
                      comp (i + 1)
                    end
              in
                comp 0
              end
          in
            if !overflowRef then
              (Real.negInf, RealVector.tabulate (p, fn _ => 0.0), RealVector.tabulate (p * p, fn _ => 0.0))
            else
              let
                val etaVec = RealArray.vector etaArr
                val llRef = ref 0.0
                val gArr = RealArray.array (p, 0.0)
                val hArr = RealArray.array (p * p, 0.0)

                fun procS s =
                  let
                    val ord = Vector.sub (strataSorted, s)
                    val ns = Vector.length ord
                    val evs = Vector.sub (strataEvents, s)
                    val ne = Vector.length evs
                    fun loopEv gIdx =
                      if gIdx >= ne then ()
                      else
                        let
                          val {t = tCur, gAtT, deaths} = Vector.sub (evs, gIdx)
                          val mJ = Vector.length deaths
                          fun subWeight idx =
                            let
                              val ti = RealVector.sub (tv, idx)
                              val ei = Vector.sub (ev, idx)
                            in
                              if ti >= tCur then 1.0
                              else if ei <> 0 andalso ei <> cause then
                                let val gi = RealVector.sub (gMinus, idx)
                                in if gi > 1.0e~12 then gAtT / gi else 0.0 end
                              else 0.0
                            end
                          fun findMax (q, hasAny, curMax) =
                            if q >= ns then (hasAny, curMax)
                            else
                              let
                                val idx = Vector.sub (ord, q)
                                val w = subWeight idx
                              in
                                if w > 0.0 then
                                  let val e = RealVector.sub (etaVec, idx)
                                  in findMax (q + 1, true, if hasAny then Real.max (curMax, e) else e) end
                                else findMax (q + 1, hasAny, curMax)
                              end
                          val (hasRisk, maxEta) = findMax (0, false, 0.0)
                        in
                          if hasRisk then
                            let
                              val survS0 = ref 0.0
                              val survS1 = RealArray.array (p, 0.0)
                              val survS2 = RealArray.array (p * p, 0.0)
                              val dS0 = ref 0.0
                              val dW1 = RealArray.array (p, 0.0)
                              val dW2 = RealArray.array (p * p, 0.0)
                              val xDead = RealArray.array (p, 0.0)
                              val etaDeadShifted = ref 0.0
                              fun accSub q =
                                if q >= ns then ()
                                else
                                  let
                                    val idx = Vector.sub (ord, q)
                                    val ti = RealVector.sub (tv, idx)
                                    val ei = Vector.sub (ev, idx)
                                    val isCauseDeath = Real.== (ti, tCur) andalso ei = cause
                                    val w = if isCauseDeath then 1.0 else subWeight idx
                                  in
                                    if w > 0.0 then
                                      let
                                        val etaShift = RealVector.sub (etaVec, idx) - maxEta
                                        val r = w * Math.exp etaShift
                                        val xOff = idx * p
                                      in
                                        if isCauseDeath then
                                          let
                                            val () = etaDeadShifted := !etaDeadShifted + etaShift
                                            val () = dS0 := !dS0 + r
                                          in
                                            if wantGradHess then
                                              let
                                                fun upd a =
                                                  if a >= p then ()
                                                  else
                                                    let
                                                      val xa = RealVector.sub (xv, xOff + a)
                                                      val rxa = r * xa
                                                      fun upd2 b =
                                                        if b >= p then ()
                                                        else (RealArray.update (dW2, a * p + b, RealArray.sub (dW2, a * p + b) + rxa * RealVector.sub (xv, xOff + b)); upd2 (b + 1))
                                                    in
                                                      RealArray.update (xDead, a, RealArray.sub (xDead, a) + xa);
                                                      RealArray.update (dW1, a, RealArray.sub (dW1, a) + rxa);
                                                      upd2 0; upd (a + 1)
                                                    end
                                              in
                                                upd 0
                                              end
                                            else ()
                                          end
                                        else
                                          let
                                            val () = survS0 := !survS0 + r
                                          in
                                            if wantGradHess then
                                              let
                                                fun u a =
                                                  if a >= p then ()
                                                  else
                                                    let
                                                      val rxa = r * RealVector.sub (xv, xOff + a)
                                                      fun u2 b =
                                                        if b >= p then ()
                                                        else (RealArray.update (survS2, a * p + b, RealArray.sub (survS2, a * p + b) + rxa * RealVector.sub (xv, xOff + b)); u2 (b + 1))
                                                    in
                                                      RealArray.update (survS1, a, RealArray.sub (survS1, a) + rxa);
                                                      u2 0; u (a + 1)
                                                    end
                                              in
                                                u 0
                                              end
                                            else ()
                                          end
                                      end
                                    else ();
                                    accSub (q + 1)
                                  end
                              val () = accSub 0
                              val survS0v = !survS0
                              val dS0v = !dS0
                            in
                              if survS0v + dS0v > 0.0 then
                                let
                                  fun ef ell =
                                    if ell >= mJ then ()
                                    else
                                      let
                                        val oneMinusC = Real.fromInt (mJ - ell) / Real.fromInt mJ
                                        val a0 = survS0v + oneMinusC * dS0v
                                        val () = llRef := !llRef - Math.ln a0
                                      in
                                        if wantGradHess then
                                          let
                                            val xBar = RealVector.tabulate (p, fn a => (RealArray.sub (survS1, a) + oneMinusC * RealArray.sub (dW1, a)) / a0)
                                            fun u a =
                                              if a >= p then ()
                                              else
                                                let
                                                  val xa = RealVector.sub (xBar, a)
                                                  val () = RealArray.update (gArr, a, RealArray.sub (gArr, a) - xa)
                                                  fun u2 b =
                                                    if b >= p then ()
                                                    else
                                                      let val dst = a * p + b
                                                          val c2 = RealArray.sub (survS2, dst) + oneMinusC * RealArray.sub (dW2, dst)
                                                      in RealArray.update (hArr, dst, RealArray.sub (hArr, dst) + (c2 / a0 - xa * RealVector.sub (xBar, b))); u2 (b + 1) end
                                                in
                                                  u2 0; u (a + 1)
                                                end
                                          in
                                            u 0
                                          end
                                        else ();
                                        ef (ell + 1)
                                      end
                                in
                                  llRef := !llRef + !etaDeadShifted;
                                  if wantGradHess then
                                    let fun addD a = if a >= p then () else (RealArray.update (gArr, a, RealArray.sub (gArr, a) + RealArray.sub (xDead, a)); addD (a + 1))
                                    in addD 0 end
                                  else ();
                                  ef 0
                                end
                              else ()
                            end
                          else ();
                          loopEv (gIdx + 1)
                        end
                  in
                    loopEv 0
                  end
                val _ =
                  let fun l s = if s >= strCount then () else (procS s; l (s + 1))
                  in l 0 end
              in
                (!llRef, RealArray.vector gArr, RealArray.vector hArr)
              end
          end

        val zeroBeta = RealVector.tabulate (p, fn _ => 0.0)
        val (nullLogLik, g0, h0) = evalFineGray (zeroBeta, true)

        fun nrLoop (iter, beta, ll, g, h) =
          let val gNorm = infNormVec g
          in
            if gNorm <= tol then (beta, ll, g, h, iter, true)
            else if iter >= maxIter then (beta, ll, g, h, iter, false)
            else
              let
                val (step, _, _, _) = solveSymPsdSystem (p, h, g)
                val stepDotG =
                  let fun d (j, a) = if j >= p then a else d (j + 1, a + RealVector.sub (step, j) * RealVector.sub (g, j))
                  in d (0, 0.0) end
                fun tryDir (dir, maxH) =
                  let
                    fun ls (hv, ss) =
                      if hv > maxH then NONE
                      else
                        let
                          val bTry = RealVector.tabulate (p, fn j => RealVector.sub (beta, j) + ss * RealVector.sub (dir, j))
                          val (llTry, _, _) = evalFineGray (bTry, false)
                        in
                          if Real.isFinite llTry andalso llTry >= ll - 1.0e~12 * (1.0 + Real.abs ll) then SOME (bTry, llTry)
                          else ls (hv + 1, 0.5 * ss)
                        end
                  in
                    ls (0, 1.0)
                  end
                val moved =
                  case (if stepDotG > 0.0 then tryDir (step, 30) else NONE) of
                    SOME pair => SOME pair
                  | NONE =>
                      let
                        val scale = if gNorm > 1.0 then 1.0 / gNorm else 1.0
                        val gDir = RealVector.map (fn v => v * scale) g
                      in
                        tryDir (gDir, 40)
                      end
              in
                case moved of
                  NONE => (beta, ll, g, h, iter, false)
                | SOME (bNext, _) =>
                    let
                      val (llN, gN, hN) = evalFineGray (bNext, true)
                      val stepDiff =
                        let fun d (j, m) = if j >= p then m else d (j + 1, Real.max (m, Real.abs (RealVector.sub (bNext, j) - RealVector.sub (beta, j))))
                        in d (0, 0.0) end
                    in
                      if infNormVec gN <= tol then (bNext, llN, gN, hN, iter + 1, true)
                      else if stepDiff <= 1.0e~14 * (1.0 + infNormVec beta) andalso Real.abs (llN - ll) <= 1.0e~12 * (1.0 + Real.abs ll) then
                        (bNext, llN, gN, hN, iter + 1, infNormVec gN <= Real.max (tol, 1.0e~6))
                      else nrLoop (iter + 1, bNext, llN, gN, hN)
                    end
              end
          end

        val (betaHat, logLikHat, gHat, hHat, iters, conv) = nrLoop (0, zeroBeta, nullLogLik, g0, h0)
        val (_, modelCov, _, aliased) = solveSymPsdSystem (p, hHat, gHat)

        (* Lin-Wei robust score-residual sandwich covariance (Efron tie-consistent, matches R survival::finegray + coxph(id=...)) *)
        val etaHat = RealVector.tabulate (n, fn i =>
          let
            val xOff = i * p
            fun dot (j, a) = if j >= p then a else dot (j + 1, a + RealVector.sub (xv, xOff + j) * RealVector.sub (betaHat, j))
          in
            dot (0, RealVector.sub (offVec, i))
          end)
        val etaScore = RealArray.array (n * p, 0.0)
        val _ =
          let
            fun procS s =
              let
                val ord = Vector.sub (strataSorted, s)
                val ns = Vector.length ord
                val evs = Vector.sub (strataEvents, s)
                val ne = Vector.length evs
                fun loopEv gIdx =
                  if gIdx >= ne then ()
                  else
                    let
                      val {t = tCur, gAtT, deaths} = Vector.sub (evs, gIdx)
                      val mJ = Vector.length deaths
                      fun subWeight idx =
                        let
                          val ti = RealVector.sub (tv, idx)
                          val ei = Vector.sub (ev, idx)
                        in
                          if ti >= tCur then 1.0
                          else if ei <> 0 andalso ei <> cause then
                            let val gi = RealVector.sub (gMinus, idx)
                            in if gi > 1.0e~12 then gAtT / gi else 0.0 end
                          else 0.0
                        end
                      fun findMax (q, hasAny, curMax) =
                        if q >= ns then (hasAny, curMax)
                        else
                          let
                            val idx = Vector.sub (ord, q)
                            val w = subWeight idx
                          in
                            if w > 0.0 then
                              let val e = RealVector.sub (etaHat, idx)
                              in findMax (q + 1, true, if hasAny then Real.max (curMax, e) else e) end
                            else findMax (q + 1, hasAny, curMax)
                          end
                      val (hasRisk, maxEta) = findMax (0, false, 0.0)
                    in
                      if hasRisk then
                        let
                          val survS0 = ref 0.0
                          val survS1 = RealArray.array (p, 0.0)
                          val dS0 = ref 0.0
                          val dW1 = RealArray.array (p, 0.0)
                          fun accR q =
                            if q >= ns then ()
                            else
                              let
                                val idx = Vector.sub (ord, q)
                                val ti = RealVector.sub (tv, idx)
                                val ei = Vector.sub (ev, idx)
                                val isCauseDeath = Real.== (ti, tCur) andalso ei = cause
                                val w = if isCauseDeath then 1.0 else subWeight idx
                              in
                                if w > 0.0 then
                                  let
                                    val r = w * Math.exp (RealVector.sub (etaHat, idx) - maxEta)
                                    val xOff = idx * p
                                  in
                                    if isCauseDeath then
                                      let
                                        val () = dS0 := !dS0 + r
                                        fun u a = if a >= p then () else (RealArray.update (dW1, a, RealArray.sub (dW1, a) + r * RealVector.sub (xv, xOff + a)); u (a + 1))
                                      in u 0 end
                                    else
                                      let
                                        val () = survS0 := !survS0 + r
                                        fun u a = if a >= p then () else (RealArray.update (survS1, a, RealArray.sub (survS1, a) + r * RealVector.sub (xv, xOff + a)); u (a + 1))
                                      in u 0 end
                                  end
                                else ();
                                accR (q + 1)
                              end
                          val () = accR 0
                          val survS0v = !survS0
                          val dS0v = !dS0
                        in
                          if survS0v + dS0v > 0.0 then
                            let
                              val sumDh = ref 0.0
                              val sumDhWt = ref 0.0
                              val sumXBar = RealArray.array (p, 0.0)
                              val sumDhXBar = RealArray.array (p, 0.0)
                              val sumDhWtXBar = RealArray.array (p, 0.0)
                              fun accEf ell =
                                if ell >= mJ then ()
                                else
                                  let
                                    val oneMinusC = Real.fromInt (mJ - ell) / Real.fromInt mJ
                                    val a0 = survS0v + oneMinusC * dS0v
                                    val invA0 = 1.0 / a0
                                    val invA0Wt = oneMinusC * invA0
                                    val () = sumDh := !sumDh + invA0
                                    val () = sumDhWt := !sumDhWt + invA0Wt
                                    fun uA a =
                                      if a >= p then ()
                                      else
                                        let val xb = (RealArray.sub (survS1, a) + oneMinusC * RealArray.sub (dW1, a)) * invA0
                                        in
                                          RealArray.update (sumXBar, a, RealArray.sub (sumXBar, a) + xb);
                                          RealArray.update (sumDhXBar, a, RealArray.sub (sumDhXBar, a) + invA0 * xb);
                                          RealArray.update (sumDhWtXBar, a, RealArray.sub (sumDhWtXBar, a) + invA0Wt * xb);
                                          uA (a + 1)
                                        end
                                  in
                                    uA 0; accEf (ell + 1)
                                  end
                              val () = accEf 0
                              val invMj = 1.0 / Real.fromInt mJ
                              val dhFull = !sumDh
                              val dhWt = !sumDhWt
                              fun updR q =
                                if q >= ns then ()
                                else
                                  let
                                    val idx = Vector.sub (ord, q)
                                    val ti = RealVector.sub (tv, idx)
                                    val ei = Vector.sub (ev, idx)
                                    val isCauseDeath = Real.== (ti, tCur) andalso ei = cause
                                    val w = if isCauseDeath then 1.0 else subWeight idx
                                  in
                                    if w > 0.0 then
                                      let
                                        val r = w * Math.exp (RealVector.sub (etaHat, idx) - maxEta)
                                        val xOff = idx * p
                                      in
                                        if isCauseDeath then
                                          let
                                            fun uA a =
                                              if a >= p then ()
                                              else
                                                let
                                                  val xa = RealVector.sub (xv, xOff + a)
                                                  val delta = (xa - invMj * RealArray.sub (sumXBar, a))
                                                            - r * (xa * dhWt - RealArray.sub (sumDhWtXBar, a))
                                                in
                                                  RealArray.update (etaScore, xOff + a, RealArray.sub (etaScore, xOff + a) + delta);
                                                  uA (a + 1)
                                                end
                                          in uA 0 end
                                        else
                                          let
                                            fun uA a =
                                              if a >= p then ()
                                              else
                                                let
                                                  val xa = RealVector.sub (xv, xOff + a)
                                                  val delta = ~(r * (xa * dhFull - RealArray.sub (sumDhXBar, a)))
                                                in
                                                  RealArray.update (etaScore, xOff + a, RealArray.sub (etaScore, xOff + a) + delta);
                                                  uA (a + 1)
                                                end
                                          in uA 0 end
                                      end
                                    else ();
                                    updR (q + 1)
                                  end
                            in
                              updR 0
                            end
                          else ()
                        end
                      else ();
                      loopEv (gIdx + 1)
                    end
              in
                loopEv 0
              end
            fun l s = if s >= strCount then () else (procS s; l (s + 1))
          in
            l 0
          end

        val meat = RealArray.array (p * p, 0.0)
        val _ =
          let
            fun acc i =
              if i >= n then ()
              else
                let
                  val off = i * p
                  fun u1 a =
                    if a >= p then ()
                    else
                      let
                        val va = RealArray.sub (etaScore, off + a)
                        fun u2 b =
                          if b >= p then ()
                          else (RealArray.update (meat, a * p + b, RealArray.sub (meat, a * p + b) + va * RealArray.sub (etaScore, off + b)); u2 (b + 1))
                      in u2 0; u1 (a + 1) end
                in u1 0; acc (i + 1) end
          in acc 0 end
        val vMat = T.fromRealVector ([p, p], modelCov)
        val mMat = T.fromRealVector ([p, p], RealArray.vector meat)
        val cov = T.toRealVector (Blas.matmul (vMat, Blas.matmul (mMat, vMat)))
        val (waldStat, waldDf) = symQuadForm (p, cov, betaHat)
        val waldP = chiSqUpperP (waldStat, waldDf)
      in
        {
          n = n,
          p = p,
          nEventsCause = nCause,
          nEventsCompeting = nComp,
          nCensored = nCens,
          cause = cause,
          featureNames = fNames,
          beta = betaHat,
          aliased = aliased,
          cov = cov,
          alpha = alpha,
          logLik = logLikHat,
          nullLogLik = nullLogLik,
          waldStat = waldStat,
          waldPValue = waldP,
          scoreNorm = infNormVec gHat,
          iterations = iters,
          converged = conv
        }
      end)

  fun fineGrayCoefTable (fit : fine_gray_fit) =
    buildCoefTable (#p fit, #featureNames fit, #beta fit, #cov fit, #aliased fit, #alpha fit)

  fun fineGrayParams (fit : fine_gray_fit) = T.fromRealVector ([#p fit], #beta fit)
  fun fineGrayCovParams (fit : fine_gray_fit) = T.fromRealVector ([#p fit, #p fit], #cov fit)
  fun fineGraySummary (fit : fine_gray_fit) =
    {
      n = #n fit,
      nEventsCause = #nEventsCause fit,
      nEventsCompeting = #nEventsCompeting fit,
      nCensored = #nCensored fit,
      cause = #cause fit,
      logLik = #logLik fit,
      nullLogLik = #nullLogLik fit,
      waldStat = #waldStat fit,
      waldPValue = #waldPValue fit,
      scoreNorm = #scoreNorm fit,
      iterations = #iterations fit,
      converged = #converged fit
    }

  (* ---- 8. Parametric Accelerated Failure Time (AFT) Models (`survival::survreg` parameterization) ---- *)

  (* Temme (1979) uniform asymptotic expansion for Generalized Gamma survival S_0(z; Q) when |Q| < 0.025 *)
  fun genGammaSurvSmallQ (z : real, q : real) : real =
    if Real.abs q < 1.0e~7 then Dist.sf stdNormal z
    else
      let
        val qz = q * z
        val k = 1.0 / (q * q)
        val lam = Math.exp qz
        val r =
          if Real.abs qz < 1.0e~4 then
            qz * qz * (0.5 + qz * (1.0 / 6.0 + qz * (1.0 / 24.0 + qz / 120.0)))
          else lam - 1.0 - qz
        val etaMag = Math.sqrt (Real.max (0.0, 2.0 * r))
        val eta = if qz >= 0.0 then etaMag else ~etaMag
        val sqrtK = 1.0 / Real.abs q
        val zEff = (if z >= 0.0 then 1.0 else ~1.0) * sqrtK * etaMag
        val base = Dist.sf stdNormal zEff
        val corrTerm =
          if Real.abs qz < 1.0e~4 then
            ~1.0 / 3.0 + qz * (1.0 / 12.0 - qz / 135.0)
          else
            1.0 / (lam - 1.0) - 1.0 / eta
        val corr = Math.exp (~k * r) * invSqrt2Pi * q * corrTerm
        val res = base + corr
      in
        Real.max (1.0e~300, Real.min (1.0 - 1.0e~16, res))
      end

  fun aftErrorTerms (dist : aft_dist, qShape : real, z : real, isEvent : bool)
    : real * real * real =
    (* Returns (logContrib_wrt_z, d/dz logContrib, d^2/dz^2 logContrib),
       where total logLik term for obs i is w_i * (delta_i * (-gamma) + logContrib(z_i)) *)
    case dist of
      AftWeibull =>
        let
          val ez = if z > 500.0 then Math.exp 500.0 else Math.exp z
        in
          if isEvent then (z - ez, 1.0 - ez, ~ez)
          else (~ez, ~ez, ~ez)
        end
    | AftExponential =>
        let
          val ez = if z > 500.0 then Math.exp 500.0 else Math.exp z
        in
          if isEvent then (z - ez, 1.0 - ez, ~ez)
          else (~ez, ~ez, ~ez)
        end
    | AftLogNormal =>
        if isEvent then
          (~0.5 * ln2Pi - 0.5 * z * z, ~z, ~1.0)
        else
          let
            val lS = Special.logNdtr (~z)
            val mills =
              if z > ~20.0 then
                let val ex = Special.erfcx (z / Math.sqrt 2.0)
                in if ex > 0.0 then Math.sqrt (2.0 / Math.pi) / ex else z end
              else Math.exp (~0.5 * z * z - 0.5 * ln2Pi - lS)
            val d2 =
              if z > 1.0e4 then ~(mills / (z + 2.0 / z))
              else ~(mills * Real.max (0.0, mills - z))
          in
            (lS, ~mills, d2)
          end
    | AftLogLogistic =>
        let
          val l1p = Special.log1pexp z
          val q = Special.expit z
          val q1q = q * (1.0 - q)
        in
          if isEvent then (z - 2.0 * l1p, 1.0 - 2.0 * q, ~2.0 * q1q)
          else (~l1p, ~q, ~q1q)
        end
    | AftGenGamma =>
        if Real.abs qShape < 0.025 then
          if isEvent then
            if Real.abs qShape < 1.0e~8 then
              (~0.5 * ln2Pi - 0.5 * z * z, ~z, ~1.0)
            else
              let
                val q2 = qShape * qShape
                val k = 1.0 / q2
                val qz = qShape * z
                val (r, expm1Qz) =
                  if Real.abs qz < 1.0e~4 then
                    (qz * qz * (0.5 + qz * (1.0 / 6.0 + qz * (1.0 / 24.0 + qz * (1.0 / 120.0 + qz / 720.0)))),
                     qz * (1.0 + qz * (0.5 + qz * (1.0 / 6.0 + qz * (1.0 / 24.0 + qz / 120.0)))))
                  else
                    let val em1 = Special.expm1 qz
                    in (em1 - qz, em1) end
                val q6 = q2 * q2 * q2
                val q10 = q6 * q2 * q2
                val stirling = ~0.5 * ln2Pi - q2 / 12.0 + q6 / 360.0 - q10 / 1260.0
                val ll = stirling - k * r
                val d1 = ~(expm1Qz / qShape)
                val d2 = ~(1.0 + expm1Qz)
              in
                (ll, d1, d2)
              end
          else
            let
              val s0 = genGammaSurvSmallQ (z, qShape)
              val lS = Math.ln s0
              val h = 1.0e~5
              val lSp = Math.ln (genGammaSurvSmallQ (z + h, qShape))
              val lSm = Math.ln (genGammaSurvSmallQ (z - h, qShape))
              val d1 = (lSp - lSm) / (2.0 * h)
              val d2 = (lSp - 2.0 * lS + lSm) / (h * h)
            in
              (lS, d1, d2)
            end
        else
          let
            val k = 1.0 / (qShape * qShape)
            val qz = qShape * z
            val lnU = Math.ln k + qz
          in
            if lnU > 600.0 then
              (Real.negInf, 0.0, 0.0)
            else if isEvent then
              let
                val u = if lnU < ~37.0 then 0.0 else Math.exp lnU
                val logf = Math.ln (Real.abs qShape) + k * lnU - Special.lgamma k - u
                val d1 = (k - u) * qShape
                val d2 = ~(u * qShape * qShape)
              in
                (logf, d1, d2)
              end
            else if lnU < ~37.0 then
              let
                val lgk = Special.lgamma k
                val lgk1 = Special.lgamma (k + 1.0)
                val logP = k * lnU - lgk1
              in
                if qShape > 0.0 then
                  let
                    val pSmall = Math.exp (Real.min (0.0, logP))
                    val s0Safe = Real.max (1.0e~300, 1.0 - pSmall)
                    val lS = if pSmall < 0.5 then Special.log1p (~pSmall) else Math.ln s0Safe
                    val logFz = Math.ln (Real.abs qShape) + k * lnU - lgk
                    val fz = Math.exp logFz
                    val d1 = ~(fz / s0Safe)
                    val d2 = qShape * k * d1 - d1 * d1
                  in
                    (lS, d1, d2)
                  end
                else
                  (logP, k * qShape, 0.0)
              end
            else
              let
                val u = Math.exp lnU
                val s0 =
                  if qShape > 0.0 then Special.regGammaQ (k, u)
                  else Special.regGammaP (k, u)
                val s0Safe = Real.max (1.0e~300, s0)
                val lS = Math.ln s0Safe
                val logFz = Math.ln (Real.abs qShape) + k * lnU - u - Special.lgamma k
                val fz = Math.exp logFz
                val d1 = ~(fz / s0Safe)
                val d2 = qShape * (k - u) * d1 - d1 * d1
              in
                (lS, d1, d2)
              end
          end

  fun fitAftCore (
    dist : aft_dist,
    n : int,
    p : int,
    yv : RealVector.vector,
    ev : int vector,
    xv : RealVector.vector,
    wv : RealVector.vector,
    maxIter : int,
    tol : real
  ) : {
    beta : RealVector.vector,
    scale : real,
    shape : real option,
    cov : RealVector.vector,
    logLik : real,
    scoreNorm : real,
    iterations : int,
    converged : bool
  } =
    let
      val fixedSigma = (dist = AftExponential)
      val hasShape = (dist = AftGenGamma)
      val nBaseDim = if fixedSigma then p else p + 1

      (* Evaluate logLik, grad, negHess wrt theta = (beta, gamma) for fixed qShape *)
      fun evalTheta (qShape : real, theta : RealVector.vector, wantGradHess : bool)
        : real * RealVector.vector * RealVector.vector =
        let
          val gamma = if fixedSigma then 0.0 else RealVector.sub (theta, p)
        in
          if not (Real.isFinite gamma) orelse gamma < ~20.0 orelse gamma > 20.0 then
            (Real.negInf, RealVector.tabulate (nBaseDim, fn _ => 0.0), RealVector.tabulate (nBaseDim * nBaseDim, fn _ => 0.0))
          else
            let
              val invSig = Math.exp (~gamma)
              val llRef = ref 0.0
              val gArr = RealArray.array (nBaseDim, 0.0)
              val hArr = RealArray.array (nBaseDim * nBaseDim, 0.0)
              fun loop i =
                if i >= n then ()
                else
                  let
                    val wi = RealVector.sub (wv, i)
                  in
                    if wi > 0.0 then
                      let
                        val xOff = i * p
                        fun dot (j, a) =
                          if j >= p then a else dot (j + 1, a + RealVector.sub (xv, xOff + j) * RealVector.sub (theta, j))
                        val mu = dot (0, 0.0)
                        val z = (RealVector.sub (yv, i) - mu) * invSig
                        val isEv = (Vector.sub (ev, i) = 1)
                        val (lc, d1, d2) = aftErrorTerms (dist, qShape, z, isEv)
                        val llTerm = wi * ((if isEv then ~gamma else 0.0) + lc)
                        val () = llRef := !llRef + llTerm
                      in
                        if wantGradHess then
                          let
                            val d1W = wi * d1
                            val d2W = wi * d2
                            val invSig2 = invSig * invSig
                            fun updB a =
                              if a >= p then ()
                              else
                                let
                                  val xa = RealVector.sub (xv, xOff + a)
                                  val () = RealArray.update (gArr, a, RealArray.sub (gArr, a) - d1W * invSig * xa)
                                  fun updB2 b =
                                    if b >= p then ()
                                    else
                                      let val xb = RealVector.sub (xv, xOff + b)
                                      in
                                        RealArray.update (hArr, a * nBaseDim + b,
                                          RealArray.sub (hArr, a * nBaseDim + b) - d2W * invSig2 * xa * xb);
                                        updB2 (b + 1)
                                      end
                                in
                                  updB2 0;
                                  if not fixedSigma then
                                    let
                                      val hbg = ~(d1W * invSig + d2W * z * invSig) * xa
                                    in
                                      RealArray.update (hArr, a * nBaseDim + p, RealArray.sub (hArr, a * nBaseDim + p) + hbg);
                                      RealArray.update (hArr, p * nBaseDim + a, RealArray.sub (hArr, p * nBaseDim + a) + hbg)
                                    end
                                  else ();
                                  updB (a + 1)
                                end
                            val () = updB 0
                            val () =
                              if not fixedSigma then
                                let
                                  val gg = (if isEv then ~wi else 0.0) - d1W * z
                                  val hgg = ~(d1W * z + d2W * z * z)
                                in
                                  RealArray.update (gArr, p, RealArray.sub (gArr, p) + gg);
                                  RealArray.update (hArr, p * nBaseDim + p, RealArray.sub (hArr, p * nBaseDim + p) + hgg)
                                end
                              else ()
                          in
                            ()
                          end
                        else ()
                      end
                    else ();
                    loop (i + 1)
                  end
              val () = loop 0
            in
              (!llRef, RealArray.vector gArr, RealArray.vector hArr)
            end
        end

      (* OLS initialization of beta and residual SD *)
      val initTheta =
        let
          val xMat = T.fromRealVector ([n, p], xv)
          val yCol = T.fromRealVector ([n, 1], yv)
          val {solution, ...} = L.lstsq {rcond = NONE} (xMat, yCol)
          val b0 = T.toRealVector solution
          val rss =
            let
              fun s (i, acc) =
                if i >= n then acc
                else
                  let
                    val xOff = i * p
                    fun dot (j, a) = if j >= p then a else dot (j + 1, a + RealVector.sub (xv, xOff + j) * RealVector.sub (b0, j))
                    val r = RealVector.sub (yv, i) - dot (0, 0.0)
                  in
                    s (i + 1, acc + r * r)
                  end
            in
              s (0, 0.0)
            end
          val sd0 = Real.max (0.1, Real.min (10.0, Math.sqrt (rss / Real.fromInt (Int.max (1, n - p)))))
          val g0 = Math.ln sd0
        in
          RealVector.tabulate (nBaseDim, fn j => if j < p then RealVector.sub (b0, j) else g0)
        end

      fun optimizeFixedQ (qShape : real, theta0 : RealVector.vector) =
        let
          val (ll0, g0, h0) = evalTheta (qShape, theta0, true)
          fun loop (iter, th, ll, g, h) =
            let val gn = infNormVec g
            in
              if gn <= tol then (th, ll, g, h, iter, true)
              else if iter >= maxIter then (th, ll, g, h, iter, false)
              else
                let
                  (* Make H positive definite if needed via Levenberg-Marquardt damping *)
                  val hMat = T.fromRealVector ([nBaseDim, nBaseDim], h)
                  val sym = T.mul (T.scalar D.f64 0.5, T.add (hMat, T.transpose2d hMat))
                  val {values, vectors} = L.eigh {uplo = L.Lower} sym
                  val evs = T.toRealVector values
                  val evec = T.toRealVector vectors
                  val minEv = RealVector.sub (evs, 0)
                  val maxEv = RealVector.sub (evs, nBaseDim - 1)
                  val damp = if minEv > 1.0e~10 * Real.max (1.0, maxEv) then 0.0 else (1.0e~6 * Real.max (1.0, maxEv) - minEv)
                  val step = RealVector.tabulate (nBaseDim, fn i =>
                    let
                      fun dotK (k, acc) =
                        if k >= nBaseDim then acc
                        else
                          let
                            val lam = RealVector.sub (evs, k) + damp
                            fun vtg (m, a) =
                              if m >= nBaseDim then a
                              else vtg (m + 1, a + RealVector.sub (evec, m * nBaseDim + k) * RealVector.sub (g, m))
                            val coeff = if lam > 1.0e~14 then vtg (0, 0.0) / lam else 0.0
                          in
                            dotK (k + 1, acc + RealVector.sub (evec, i * nBaseDim + k) * coeff)
                          end
                    in
                      dotK (0, 0.0)
                    end)
                  (* Ensure ascent direction *)
                  val dirDotG =
                    let fun d (j, a) = if j >= nBaseDim then a else d (j + 1, a + RealVector.sub (step, j) * RealVector.sub (g, j))
                    in d (0, 0.0) end
                  val dir = if dirDotG > 0.0 then step else g
                  fun ls (hv, ss) =
                    if hv > 30 then NONE
                    else
                      let
                        val thTry = RealVector.tabulate (nBaseDim, fn j => RealVector.sub (th, j) + ss * RealVector.sub (dir, j))
                        val (llTry, _, _) = evalTheta (qShape, thTry, false)
                      in
                        if Real.isFinite llTry andalso llTry >= ll - 1.0e~12 * (1.0 + Real.abs ll) then SOME (thTry, llTry)
                        else ls (hv + 1, 0.5 * ss)
                      end
                  val (thN, _) =
                    case ls (0, 1.0) of
                      SOME pair => pair
                    | NONE => (th, ll)
                  val (llN, gN, hN) = evalTheta (qShape, thN, true)
                in
                  if infNormVec gN <= tol then (thN, llN, gN, hN, iter + 1, true)
                  else if Real.abs (llN - ll) <= 1.0e~14 * (1.0 + Real.abs ll) andalso infNormVec gN <= tol * 10.0 then
                    (thN, llN, gN, hN, iter + 1, true)
                  else loop (iter + 1, thN, llN, gN, hN)
                end
            end
        in
          loop (0, theta0, ll0, g0, h0)
        end
    in
      if not hasShape then
        let
          val (thHat, llHat, gHat, hHat, iters, conv) = optimizeFixedQ (1.0, initTheta)
          val (_, covHat, _, _) = solveSymPsdSystem (nBaseDim, hHat, gHat)
          val betaHat = RealVector.tabulate (p, fn j => RealVector.sub (thHat, j))
          val sigmaHat = if fixedSigma then 1.0 else Math.exp (RealVector.sub (thHat, p))
        in
          {
            beta = betaHat,
            scale = sigmaHat,
            shape = NONE,
            cov = covHat,
            logLik = llHat,
            scoreNorm = infNormVec gHat,
            iterations = iters,
            converged = conv
          }
        end
      else
        let
          (* Multi-start generalized gamma from Weibull (Q=1) and LogNormal (Q=0) *)
          val nFull = p + 2
          fun evalFull (fullTh : RealVector.vector) : real * RealVector.vector =
            let
              val thBase = RealVector.tabulate (p + 1, fn j => RealVector.sub (fullTh, j))
              val qShape = RealVector.sub (fullTh, p + 1)
            in
              if not (Real.isFinite qShape) orelse Real.abs qShape > 20.0 then
                (Real.negInf, RealVector.tabulate (nFull, fn _ => 0.0))
              else
                let
                  val (ll, gBase, _) = evalTheta (qShape, thBase, true)
                in
                  if not (Real.isFinite ll) then
                    (Real.negInf, RealVector.tabulate (nFull, fn _ => 0.0))
                  else
                    let
                      val hq = 1.0e~6
                      val (llp, _, _) = evalTheta (qShape + hq, thBase, false)
                      val (llm, _, _) = evalTheta (qShape - hq, thBase, false)
                    in
                      if not (Real.isFinite llp) orelse not (Real.isFinite llm) then
                        (Real.negInf, RealVector.tabulate (nFull, fn _ => 0.0))
                      else
                        let val gq = (llp - llm) / (2.0 * hq)
                        in (ll, RealVector.tabulate (nFull, fn j => if j <= p then RealVector.sub (gBase, j) else gq)) end
                    end
                end
            end

          val thW =
            let val wRes = fitAftCore (AftWeibull, n, p, yv, ev, xv, wv, maxIter, 1.0e~6)
            in RealVector.tabulate (nFull, fn j => if j < p then RealVector.sub (#beta wRes, j) else if j = p then Math.ln (#scale wRes) else 1.0) end
          val lnRes = fitAftCore (AftLogNormal, n, p, yv, ev, xv, wv, maxIter, 1.0e~6)
          val thLn = RealVector.tabulate (nFull, fn j =>
            if j < p then RealVector.sub (#beta lnRes, j) else if j = p then Math.ln (#scale lnRes) else 0.0)
          val thNeg = RealVector.tabulate (nFull, fn j =>
            if j < p then RealVector.sub (#beta lnRes, j) else if j = p then Math.ln (#scale lnRes) else ~0.5)
          val (llW, _) = evalFull thW
          val (llLn, _) = evalFull thLn
          val (llNeg, _) = evalFull thNeg
          val (init0, ll0) = if llW >= llLn then (thW, llW) else (thLn, llLn)
          val initRaw = if llNeg > ll0 then thNeg else init0
          val initFull = RealVector.tabulate (nFull, fn j =>
            let val v = RealVector.sub (initRaw, j)
            in
              if j = p then Real.max (~14.5, Real.min (14.5, v))
              else if j = p + 1 then Real.max (~9.5, Real.min (9.5, v))
              else v
            end)
          val loBounds = Vector.tabulate (nFull, fn j =>
            if j = p then SOME ~15.0 else if j = p + 1 then SOME ~10.0 else NONE)
          val hiBounds = Vector.tabulate (nFull, fn j =>
            if j = p then SOME 15.0 else if j = p + 1 then SOME 10.0 else NONE)

          val (optTh, iters, conv) =
            let
              val res =
                TensorOptimize.lbfgsB {
                  objective = fn t => let val (ll, _) = evalFull (T.toRealVector t) in if Real.isFinite ll then ~ll else 1.0e300 end,
                  grad = fn t => let val (_, g) = evalFull (T.toRealVector t) in T.fromRealVector ([nFull], RealVector.map (fn x => ~x) g) end,
                  initial = T.fromRealVector ([nFull], initFull),
                  lower = loBounds,
                  upper = hiBounds,
                  historySize = 15,
                  gradTol = tol,
                  stepTol = 1.0e~14,
                  maxIter = maxIter
                }
            in
              (#params res, #iterations res, #converged res)
            end
            handle _ => (T.fromRealVector ([nFull], initFull), 0, false)
          val optVec = T.toRealVector optTh
          val (llFin, gFin) = evalFull optVec
          (* Compute finite-difference Hessian of negLogLik at optimum for covariance *)
          val hFinArr = RealArray.array (nFull * nFull, 0.0)
          val _ =
            let
              val hStep = 1.0e~5
              fun col j =
                if j >= nFull then ()
                else
                  let
                    val vp = RealVector.tabulate (nFull, fn i => RealVector.sub (optVec, i) + (if i = j then hStep else 0.0))
                    val vm = RealVector.tabulate (nFull, fn i => RealVector.sub (optVec, i) - (if i = j then hStep else 0.0))
                    val (_, gp) = evalFull vp
                    val (_, gm) = evalFull vm
                    fun row i =
                      if i >= nFull then ()
                      else
                        let val hij = ~((RealVector.sub (gp, i) - RealVector.sub (gm, i)) / (2.0 * hStep))
                        in RealArray.update (hFinArr, i * nFull + j, hij); row (i + 1) end
                  in
                    row 0; col (j + 1)
                  end
            in
              col 0
            end
          val hFinSym = RealVector.tabulate (nFull * nFull, fn idx =>
            let val i = idx div nFull val j = idx mod nFull
            in 0.5 * (RealArray.sub (hFinArr, idx) + RealArray.sub (hFinArr, j * nFull + i)) end)
          val (_, covHat, _, _) = solveSymPsdSystem (nFull, hFinSym, gFin)
        in
          {
            beta = RealVector.tabulate (p, fn j => RealVector.sub (optVec, j)),
            scale = Math.exp (RealVector.sub (optVec, p)),
            shape = SOME (RealVector.sub (optVec, p + 1)),
            cov = covHat,
            logLik = llFin,
            scoreNorm = infNormVec gFin,
            iterations = iters,
            converged = conv
          }
        end
    end

  fun fitAft {dist, time, event, x, offset, weights, featureNames, alpha, maxIter, tol} : aft_fit =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val () = checkMaxIterAndTol (maxIter, tol)
        val (n, tv) = checkF64Vec1D ("time", NONE, time)
        val () =
          let fun chk i = if i >= n then () else if RealVector.sub (tv, i) <= 0.0 then StatsError.fail (StatsError.InvalidInput, "AFT survival time must be > 0") else chk (i + 1)
          in chk 0 end
        val ev = checkBinaryEvent ("event", n, event)
        val (p, xv, fNames) = checkDesign (x, n, featureNames)
        val wv = checkWeights (n, weights)
        val offVec =
          case offset of
            NONE => RealVector.tabulate (n, fn _ => 0.0)
          | SOME ot => #2 (checkF64Vec1D ("offset", SOME n, ot))
        val nEvents =
          let fun c (i, a) = if i >= n then a else c (i + 1, a + Vector.sub (ev, i))
          in c (0, 0) end
        val () =
          if nEvents = 0 then
            StatsError.fail (StatsError.InsufficientData, "fitAft requires at least one event")
          else ()
        val yv = RealVector.tabulate (n, fn i => Math.ln (RealVector.sub (tv, i)) - RealVector.sub (offVec, i))
        val res = fitAftCore (dist, n, p, yv, ev, xv, wv, maxIter, tol)
        val xNull = RealVector.tabulate (n, fn _ => 1.0)
        val nullRes = fitAftCore (dist, n, 1, yv, ev, xNull, wv, maxIter, tol)
        val kParams =
          case dist of
            AftExponential => p
          | AftGenGamma => p + 2
          | _ => p + 1
        val jacobian =
          let
            fun sumJ (i, acc) =
              if i >= n then acc
              else if Vector.sub (ev, i) = 1 then
                sumJ (i + 1, acc + RealVector.sub (wv, i) * Math.ln (RealVector.sub (tv, i)))
              else sumJ (i + 1, acc)
          in
            sumJ (0, 0.0)
          end
        val ll = #logLik res - jacobian
        val nullLl = #logLik nullRes - jacobian
        val lrtStat = Real.max (0.0, 2.0 * (ll - nullLl))
        val hasInt =
          let
            fun chkCol j =
              if j >= p then false
              else
                let
                  fun allOne i = if i >= n then true else Real.abs (RealVector.sub (xv, i * p + j) - 1.0) <= 1.0e~12 andalso allOne (i + 1)
                in
                  if allOne 0 then true else chkCol (j + 1)
                end
          in
            chkCol 0
          end
        val lrtDf = if hasInt then Int.max (0, p - 1) else p
        val lrtP = if lrtDf = 0 then 1.0 else chiSqUpperP (lrtStat, lrtDf)
        val aic = ~2.0 * ll + 2.0 * Real.fromInt kParams
        val bic = ~2.0 * ll + Math.ln (Real.fromInt n) * Real.fromInt kParams
      in
        {
          dist = dist,
          n = n,
          p = p,
          nEvents = nEvents,
          featureNames = fNames,
          beta = #beta res,
          scale = #scale res,
          shape = #shape res,
          cov = #cov res,
          alpha = alpha,
          logLik = ll,
          nullLogLik = nullLl,
          lrtStat = lrtStat,
          lrtPValue = lrtP,
          aic = aic,
          bic = bic,
          scoreNorm = #scoreNorm res,
          iterations = #iterations res,
          converged = #converged res
        }
      end)

  fun aftCoefTable (fit : aft_fit) : Regression.coef_row vector =
    let
      val p = #p fit
      val cDim =
        case #dist fit of
          AftExponential => p
        | AftGenGamma => p + 2
        | _ => p + 1
      val betaCov = RealVector.tabulate (p * p, fn idx =>
        RealVector.sub (#cov fit, (idx div p) * cDim + (idx mod p)))
      val noAlias = Vector.tabulate (p, fn _ => false)
    in
      buildCoefTable (p, #featureNames fit, #beta fit, betaCov, noAlias, #alpha fit)
    end

  fun aftParams (fit : aft_fit) = T.fromRealVector ([#p fit], #beta fit)
  fun aftScale (fit : aft_fit) = #scale fit
  fun aftShape (fit : aft_fit) = #shape fit
  fun aftCovParams (fit : aft_fit) =
    let
      val p = #p fit
      val cDim =
        case #dist fit of
          AftExponential => p
        | AftGenGamma => p + 2
        | _ => p + 1
    in
      T.fromRealVector ([cDim, cDim], #cov fit)
    end

  fun aftSummary (fit : aft_fit) =
    let
      val p = #p fit
      val cDim =
        case #dist fit of
          AftExponential => p
        | AftGenGamma => p + 2
        | _ => p + 1
      val scaleSe =
        if #dist fit = AftExponential then 0.0
        else
          let val vGamma = Real.max (0.0, RealVector.sub (#cov fit, p * cDim + p))
          in #scale fit * Math.sqrt vGamma end
    in
      {
        dist = #dist fit,
        n = #n fit,
        nEvents = #nEvents fit,
        scale = #scale fit,
        scaleSe = scaleSe,
        shape = #shape fit,
        logLik = #logLik fit,
        nullLogLik = #nullLogLik fit,
        lrtStat = #lrtStat fit,
        lrtPValue = #lrtPValue fit,
        aic = #aic fit,
        bic = #bic fit,
        scoreNorm = #scoreNorm fit,
        iterations = #iterations fit,
        converged = #converged fit
      }
    end

  fun aftErrorQuantile (dist : aft_dist, shapeOpt : real option, p : real) : real =
    case dist of
      AftWeibull => Math.ln (~(Math.ln (1.0 - p)))
    | AftExponential => Math.ln (~(Math.ln (1.0 - p)))
    | AftLogNormal => Dist.quantile stdNormal p
    | AftLogLogistic => Math.ln (p / (1.0 - p))
    | AftGenGamma =>
        let val q = Option.getOpt (shapeOpt, 0.0)
        in
          if Real.abs q < 1.0e~6 then Dist.quantile stdNormal p
          else
            let
              val k = 1.0 / (q * q)
              val pEff = if q > 0.0 then p else 1.0 - p
              val lxApprox = (Math.ln pEff + Special.lgamma (k + 1.0)) / k
            in
              if lxApprox <= ~700.0 then
                (lxApprox - Math.ln k) / q
              else
                let
                  val gamQ = Dist.quantile (Dist.GammaDist {shape = k, rate = 1.0}) pEff
                in
                  Math.ln (Real.max (1.0e~300, gamQ) / k) / q
                end
            end
        end

  fun aftPredict (fit : aft_fit) {xNew, offsetNew, p} =
    translateBoundary (fn () =>
      let
        val () = checkAlpha p
        val nCols = #p fit
        val (nNew, xvNew) =
          case T.shape xNew of
            [r, c] =>
              if r <= 0 then StatsError.fail (StatsError.EmptyData, "xNew must be non-empty")
              else if c <> nCols then StatsError.fail (StatsError.ShapeMismatch, "xNew column count must match fitted p")
              else if r > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "xNew exceeds maxSamples")
              else
                let val v = T.toRealVector xNew
                in checkFiniteVec ("xNew", v); (r, v) end
          | _ => StatsError.fail (StatsError.ShapeMismatch, "xNew must be a 2-D [nNew, p] tensor")
        val offNew =
          case offsetNew of
            NONE => RealVector.tabulate (nNew, fn _ => 0.0)
          | SOME ot => #2 (checkF64Vec1D ("offsetNew", SOME nNew, ot))
        val beta = #beta fit
        val sigma = #scale fit
        val qMed = aftErrorQuantile (#dist fit, #shape fit, 0.5)
        val qP = aftErrorQuantile (#dist fit, #shape fit, p)
        val lpArr = RealArray.array (nNew, 0.0)
        val medArr = RealArray.array (nNew, 0.0)
        val qpArr = RealArray.array (nNew, 0.0)
        fun loop i =
          if i >= nNew then ()
          else
            let
              val xOff = i * nCols
              fun dot (j, a) = if j >= nCols then a else dot (j + 1, a + RealVector.sub (xvNew, xOff + j) * RealVector.sub (beta, j))
              val lp = dot (0, RealVector.sub (offNew, i))
            in
              RealArray.update (lpArr, i, lp);
              RealArray.update (medArr, i, Math.exp (lp + sigma * qMed));
              RealArray.update (qpArr, i, Math.exp (lp + sigma * qP));
              loop (i + 1)
            end
        val () = loop 0
      in
        {
          linearPredictor = T.fromRealVector ([nNew], RealArray.vector lpArr),
          medianTime = T.fromRealVector ([nNew], RealArray.vector medArr),
          quantileTime = T.fromRealVector ([nNew], RealArray.vector qpArr)
        }
      end)

  (* ---- 9. Shared Gamma Frailty Cox Model (EM / Penalized Partial Likelihood) ---- *)

  fun fitGammaFrailty {
    time, event, x, cluster, startTime, strata, offset,
    tieMethod, featureNames, alpha, maxIter, tol
  } : frailty_fit =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val () = checkMaxIterAndTol (maxIter, tol)
        val (n, tv) = checkF64Vec1D ("time", NONE, time)
        val ev = checkBinaryEvent ("event", n, event)
        val (p, xvRaw, fNames) = checkDesign (x, n, featureNames)
        val (clLabels, clIdx) = factorizeI64 (checkI64Vec1D ("cluster", n, cluster))
        val nClusters = Vector.length clLabels
        val startVecOpt =
          case startTime of
            NONE => NONE
          | SOME st =>
              let
                val (_, sv) = checkF64Vec1D ("startTime", SOME n, st)
                fun chk i = if i >= n then () else if RealVector.sub (sv, i) >= RealVector.sub (tv, i) then StatsError.fail (StatsError.InvalidInput, "startTime must be < time") else chk (i + 1)
                val () = chk 0
              in SOME sv end
        val offVec =
          case offset of
            NONE => RealVector.tabulate (n, fn _ => 0.0)
          | SOME ot => #2 (checkF64Vec1D ("offset", SOME n, ot))
        val (strCount, strIdx) =
          case strata of
            NONE => (1, Vector.tabulate (n, fn _ => 0))
          | SOME st =>
              let val (sL, sI) = factorizeI64 (checkI64Vec1D ("strata", n, st))
              in (Vector.length sL, sI) end
        val nEvents =
          let fun c (i, a) = if i >= n then a else c (i + 1, a + Vector.sub (ev, i))
          in c (0, 0) end
        val () =
          if nEvents = 0 then
            StatsError.fail (StatsError.InsufficientData, "fitGammaFrailty requires at least one event")
          else if nClusters < 2 then
            StatsError.fail (StatsError.InsufficientData, "fitGammaFrailty requires at least 2 clusters")
          else ()

        val clEvents = Array.array (nClusters, 0)
        val _ =
          let fun cnt i = if i >= n then () else (if Vector.sub (ev, i) = 1 then Array.update (clEvents, Vector.sub (clIdx, i), Array.sub (clEvents, Vector.sub (clIdx, i)) + 1) else (); cnt (i + 1))
          in cnt 0 end

        (* Fit no-frailty baseline Cox model for reference logLik and initial beta *)
        val noFrailtyFit = fitCoxPh {
          time = time, event = event, x = x, startTime = startTime, strata = strata,
          offset = offset, weights = NONE, cluster = NONE, robust = false,
          tieMethod = tieMethod, ridge = 0.0, featureNames = featureNames,
          alpha = alpha, maxIter = maxIter, tol = Real.min (tol, 1.0e~8)
        }

        (* Center x *)
        val xMeans = #xMeans noFrailtyFit
        val xv = RealVector.tabulate (n * p, fn idx =>
          RealVector.sub (xvRaw, idx) - RealVector.sub (xMeans, idx mod p))

        val strataSorted =
          let
            val buckets = Array.array (strCount, [] : int list)
            fun add i = if i >= n then () else (Array.update (buckets, Vector.sub (strIdx, i), i :: Array.sub (buckets, Vector.sub (strIdx, i))); add (i + 1))
            val () = add 0
          in
            Vector.tabulate (strCount, fn s =>
              Vector.fromList (mergeSort (fn (i, j) => Real.compare (RealVector.sub (tv, i), RealVector.sub (tv, j))) (Array.sub (buckets, s))))
          end

        val strataEventGroups = Vector.tabulate (strCount, fn s =>
          let
            val ord = Vector.sub (strataSorted, s)
            val ns = Vector.length ord
            fun build (pos, acc) =
              if pos >= ns then Vector.fromList (List.rev acc)
              else
                let
                  val tCur = RealVector.sub (tv, Vector.sub (ord, pos))
                  fun consume (q, dIdxs) =
                    if q >= ns then (q, List.rev dIdxs)
                    else
                      let val idx = Vector.sub (ord, q)
                      in
                        if Real.== (RealVector.sub (tv, idx), tCur) then
                          consume (q + 1, if Vector.sub (ev, idx) = 1 then idx :: dIdxs else dIdxs)
                        else (q, List.rev dIdxs)
                      end
                  val (pos', dIdxs) = consume (pos, [])
                in
                  case dIdxs of
                    [] => build (pos', acc)
                  | _ => build (pos', {t = tCur, stopStartPos = pos, deaths = Vector.fromList dIdxs} :: acc)
                end
          in
            build (0, [])
          end)

        (* Max-shifted Breslow event log-hazard sum and cluster cumulative hazards H_c *)
        fun computeBreslowClusterHaz (lp : RealVector.vector, logZ : RealVector.vector) : real * RealVector.vector =
          let
            val hClArr = RealArray.array (nClusters, 0.0)
            val llEvH = ref 0.0
            fun procS s =
              let
                val ord = Vector.sub (strataSorted, s)
                val ns = Vector.length ord
                val evs = Vector.sub (strataEventGroups, s)
                val ne = Vector.length evs
                val dhShifted = RealArray.array (ne, 0.0)
                val shiftArr = RealArray.array (ne, 0.0)
                fun evLoop gIdx =
                  if gIdx >= ne then ()
                  else
                    let
                      val {t = tCur, stopStartPos, deaths} = Vector.sub (evs, gIdx)
                      val mJ = Vector.length deaths
                      fun findMax (q, hasAny, curMax) =
                        if q >= ns then (hasAny, curMax)
                        else
                          let
                            val idx = Vector.sub (ord, q)
                            val ok = case startVecOpt of NONE => true | SOME sv => RealVector.sub (sv, idx) < tCur
                          in
                            if ok then
                              let val e = RealVector.sub (lp, idx)
                              in findMax (q + 1, true, if hasAny then Real.max (curMax, e) else e) end
                            else findMax (q + 1, hasAny, curMax)
                          end
                      val (hasRisk, maxEta) = findMax (stopStartPos, false, 0.0)
                      fun sumS0 (q, acc) =
                        if q >= ns then acc
                        else
                          let
                            val idx = Vector.sub (ord, q)
                            val ok = case startVecOpt of NONE => true | SOME sv => RealVector.sub (sv, idx) < tCur
                          in
                            sumS0 (q + 1, if ok then acc + Math.exp (RealVector.sub (lp, idx) - maxEta) else acc)
                          end
                      val s0Shifted = if hasRisk then sumS0 (stopStartPos, 0.0) else 0.0
                      val dhS = if s0Shifted > 0.0 then Real.fromInt mJ / s0Shifted else 0.0
                      val () = RealArray.update (dhShifted, gIdx, dhS)
                      val () = RealArray.update (shiftArr, gIdx, maxEta)
                      val logDhS = Math.ln (Real.max (1.0e~300, dhS))
                      val () =
                        let
                          fun accD u =
                            if u >= mJ then ()
                            else
                              let
                                val idx = Vector.sub (deaths, u)
                                val etaBase = RealVector.sub (lp, idx) - RealVector.sub (logZ, Vector.sub (clIdx, idx))
                              in
                                llEvH := !llEvH + logDhS + (etaBase - maxEta);
                                accD (u + 1)
                              end
                        in
                          accD 0
                        end
                    in
                      evLoop (gIdx + 1)
                    end
                val () = evLoop 0
                fun subLoop pos =
                  if pos >= ns then ()
                  else
                    let
                      val idx = Vector.sub (ord, pos)
                      val tStop = RealVector.sub (tv, idx)
                      val tStart = case startVecOpt of NONE => Real.negInf | SOME sv => RealVector.sub (sv, idx)
                      val c = Vector.sub (clIdx, idx)
                      val etaBase = RealVector.sub (lp, idx) - RealVector.sub (logZ, c)
                      fun sumH (gIdx, acc) =
                        if gIdx >= ne then acc
                        else
                          let val tj = #t (Vector.sub (evs, gIdx))
                          in
                            if tj <= tStart then sumH (gIdx + 1, acc)
                            else if tj > tStop then acc
                            else
                              let
                                val term = RealArray.sub (dhShifted, gIdx)
                                           * Math.exp (Real.min (700.0, etaBase - RealArray.sub (shiftArr, gIdx)))
                              in
                                sumH (gIdx + 1, acc + term)
                              end
                          end
                      val hi = sumH (0, 0.0)
                    in
                      RealArray.update (hClArr, c, RealArray.sub (hClArr, c) + hi);
                      subLoop (pos + 1)
                    end
              in
                subLoop 0
              end
            fun l s = if s >= strCount then () else (procS s; l (s + 1))
            val () = l 0
          in
            (!llEvH, RealArray.vector hClArr)
          end

        (* Cancellation-free integrated gamma-frailty marginal penalty *)
        fun margPenaltyFn (nu : real, hClVec : RealVector.vector) : real =
          let
            fun sumC (c, acc) =
              if c >= nClusters then acc
              else
                let
                  val dcInt = Array.sub (clEvents, c)
                  val dc = Real.fromInt dcInt
                  val hc = RealVector.sub (hClVec, c)
                  fun sumLog (k, s) =
                    if k >= dcInt then s
                    else sumLog (k + 1, s + Special.log1p (Real.fromInt k / nu))
                  val term = sumLog (0, 0.0) - (nu + dc) * Special.log1p (hc / nu)
                in
                  sumC (c + 1, acc + term)
                end
          in
            sumC (0, 0.0)
          end

        (* Given frailty variance theta > 0 (nu = 1/theta), run EM alternating beta and z_c,
           returning marginal integrated log-likelihood and converged state *)
        fun solveAtTheta (theta : real, betaStart : RealVector.vector) =
          let
            val nu = 1.0 / Real.max (1.0e~6, theta)
            val zArr = RealArray.array (nClusters, 1.0)
            val logZArr = RealArray.array (nClusters, 0.0)
            val innerMax = Int.min (60, maxIter)

            fun emStep (emIt, betaCur) =
              let
                val logZCur = RealArray.vector logZArr
                val offWithFrailty = T.fromRealVector ([n], RealVector.tabulate (n, fn i =>
                  RealVector.sub (offVec, i) + RealVector.sub (logZCur, Vector.sub (clIdx, i))))
                val cox = fitCoxPh {
                  time = time, event = event, x = x, startTime = startTime, strata = strata,
                  offset = SOME offWithFrailty, weights = NONE, cluster = NONE, robust = false,
                  tieMethod = tieMethod, ridge = 0.0, featureNames = featureNames,
                  alpha = alpha, maxIter = innerMax, tol = 1.0e~8
                }
                val betaNew = #beta cox
                val (llEvH, hClVec) = computeBreslowClusterHaz (#lp cox, logZCur)

                (* Update posterior frailty means z_c = (nu + D_c) / (nu + H_c), re-centered to exact
                   MLE invariant mean(z) = 1.0 to eliminate slow scale-drift along (z, H_0) *)
                val zRawArr = RealArray.array (nClusters, 1.0)
                val zMean =
                  let
                    fun compRaw (c, sumZ) =
                      if c >= nClusters then sumZ / Real.fromInt nClusters
                      else
                        let
                          val dc = Real.fromInt (Array.sub (clEvents, c))
                          val hc = RealVector.sub (hClVec, c)
                          val zRaw = (nu + dc) / (nu + hc)
                        in
                          RealArray.update (zRawArr, c, zRaw);
                          compRaw (c + 1, sumZ + zRaw)
                        end
                  in
                    Real.max (1.0e~300, compRaw (0, 0.0))
                  end
                val maxZDiff = ref 0.0
                val () =
                  let
                    fun updC c =
                      if c >= nClusters then ()
                      else
                        let
                          val zNew = RealArray.sub (zRawArr, c) / zMean
                          val diff = Real.abs (zNew - RealArray.sub (zArr, c))
                        in
                          if diff > !maxZDiff then maxZDiff := diff else ();
                          RealArray.update (zArr, c, zNew);
                          RealArray.update (logZArr, c, Math.ln (Real.max (1.0e~300, zNew)));
                          updC (c + 1)
                        end
                  in
                    updC 0
                  end
                val bDiff =
                  let fun d (j, m) = if j >= p then m else d (j + 1, Real.max (m, Real.abs (RealVector.sub (betaNew, j) - RealVector.sub (betaCur, j))))
                  in d (0, 0.0) end
                val emLimit = Int.max (40, Int.min (120, maxIter))
              in
                if (!maxZDiff <= 1.0e~7 andalso bDiff <= 1.0e~7) orelse emIt >= emLimit then
                  let
                    val margLl = llEvH + margPenaltyFn (nu, hClVec)
                  in
                    (margLl, cox, RealArray.vector zArr, RealArray.vector logZArr, hClVec, emIt)
                  end
                else
                  emStep (emIt + 1, betaNew)
              end
          in
            emStep (1, betaStart)
          end

        (* Golden-section search over log(theta) in [ln(1e-4), ln(10.0)] *)
        val betaInit = #beta noFrailtyFit
        val phi = 0.5 * (Math.sqrt 5.0 - 1.0)
        fun evalLogTheta (lt : real) : real =
          #1 (solveAtTheta (Math.exp lt, betaInit))

        val (lo0, hi0) = (Math.ln 1.0e~4, Math.ln 10.0)
        val x1_0 = hi0 - phi * (hi0 - lo0)
        val x2_0 = lo0 + phi * (hi0 - lo0)
        val f1_0 = evalLogTheta x1_0
        val f2_0 = evalLogTheta x2_0
        fun golden (step, lo, hi, x1, x2, f1, f2) =
          if step >= 24 orelse (hi - lo) <= 1.0e~4 then
            0.5 * (lo + hi)
          else if f1 < f2 then
            let
              val lo' = x1
              val x1' = x2
              val f1' = f2
              val x2' = lo' + phi * (hi - lo')
              val f2' = evalLogTheta x2'
            in
              golden (step + 1, lo', hi, x1', x2', f1', f2')
            end
          else
            let
              val hi' = x2
              val x2' = x1
              val f2' = f1
              val x1' = hi' - phi * (hi' - lo)
              val f1' = evalLogTheta x1'
            in
              golden (step + 1, lo, hi', x1', x2', f1', f2')
            end
        val bestLogTheta = golden (0, lo0, hi0, x1_0, x2_0, f1_0, f2_0)
        val bestTheta = Math.exp bestLogTheta
        val (margLlBest, coxBest, zHat, logZHat, hClHat, emIters) = solveAtTheta (bestTheta, betaInit)
        (* Exact boundary limit theta -> 0 (standard Cox PH) *)
        val zeroLogZ = RealVector.tabulate (nClusters, fn _ => 0.0)
        val (llEvH0, hClZero) = computeBreslowClusterHaz (#lp noFrailtyFit, zeroLogZ)
        val margLlZero =
          let
            fun sumH (c, acc) = if c >= nClusters then acc else sumH (c + 1, acc + RealVector.sub (hClZero, c))
          in
            llEvH0 - sumH (0, 0.0)
          end
        val (thetaHat, margLlHat, coxHat, zFinal, logZFinal, hClFinal) =
          if margLlZero >= margLlBest then
            (0.0, margLlZero, noFrailtyFit, RealVector.tabulate (nClusters, fn _ => 1.0), zeroLogZ, hClZero)
          else
            (bestTheta, margLlBest, coxBest, zHat, logZHat, hClHat)

        (* Frailty SE via symmetric central difference of marginal profile wrt theta *)
        val thetaSe =
          if thetaHat <= 1.0e~5 then 0.0
          else
            let
              val ht = Real.min (Real.max (1.0e~4, 0.02 * thetaHat), 0.5 * thetaHat)
              val fp = #1 (solveAtTheta (thetaHat + ht, #beta coxHat))
              val fm = #1 (solveAtTheta (thetaHat - ht, #beta coxHat))
              val curv = ~((fp - 2.0 * margLlHat + fm) / (ht * ht))
            in
              if curv > 1.0e~12 then Math.sqrt (1.0 / curv) else 0.0
            end

        (* Effective degrees of freedom and exact Cox PPL Schur-complement covariance *)
        val nuHat = if thetaHat > 1.0e~6 then 1.0 / thetaHat else 1.0e6
        val dfFrailty =
          if thetaHat <= 1.0e~6 then 0.0
          else
            let
              fun s (c, acc) =
                if c >= nClusters then acc
                else
                  let val hc = RealVector.sub (hClFinal, c)
                  in s (c + 1, acc + hc / (hc + nuHat)) end
            in
              s (0, 0.0)
            end
        val dfEff = Real.fromInt (#rank coxHat) + dfFrailty

        (* Exact Cox PPL Schur-complement covariance:
           cov_beta = (I_bb - I_bg (I_gg + diag(nu * z_c))^{-1} I_gb)^{-1}
           matching R survival::coxph(... + frailty(cluster, distribution="gamma", sparse=FALSE)). *)
        val covHat =
          if thetaHat <= 1.0e~6 then #modelCov coxHat
          else
            let
              val lpHat = #lp coxHat
              val ibbArr = RealArray.array (p * p, 0.0)
              val ibgArr = RealArray.array (p * nClusters, 0.0)
              val iggArr = RealArray.array (nClusters * nClusters, 0.0)
              val useBreslow = (tieMethod = TieBreslow)
              fun procS s =
                let
                  val ord = Vector.sub (strataSorted, s)
                  val ns = Vector.length ord
                  val evs = Vector.sub (strataEventGroups, s)
                  val ne = Vector.length evs
                  fun loopEv gIdx =
                    if gIdx >= ne then ()
                    else
                      let
                        val {t = tCur, stopStartPos, deaths} = Vector.sub (evs, gIdx)
                        val mJ = Vector.length deaths
                        fun findMax (q, hasAny, curMax) =
                          if q >= ns then (hasAny, curMax)
                          else
                            let
                              val idx = Vector.sub (ord, q)
                              val ok = case startVecOpt of NONE => true | SOME sv => RealVector.sub (sv, idx) < tCur
                            in
                              if ok then
                                let val e = RealVector.sub (lpHat, idx)
                                in findMax (q + 1, true, if hasAny then Real.max (curMax, e) else e) end
                              else findMax (q + 1, hasAny, curMax)
                            end
                        val (hasRisk, maxEta) = findMax (stopStartPos, false, 0.0)
                      in
                        if hasRisk then
                          let
                            val survS0 = ref 0.0
                            val dS0 = ref 0.0
                            val survX1 = RealArray.array (p, 0.0)
                            val dX1 = RealArray.array (p, 0.0)
                            val survX2 = RealArray.array (p * p, 0.0)
                            val dX2 = RealArray.array (p * p, 0.0)
                            val survG1 = RealArray.array (nClusters, 0.0)
                            val dG1 = RealArray.array (nClusters, 0.0)
                            val survXG = RealArray.array (p * nClusters, 0.0)
                            val dXG = RealArray.array (p * nClusters, 0.0)
                            fun accSub q =
                              if q >= ns then ()
                              else
                                let
                                  val idx = Vector.sub (ord, q)
                                  val ok = case startVecOpt of NONE => true | SOME sv => RealVector.sub (sv, idx) < tCur
                                in
                                  if ok then
                                    let
                                      val r = Math.exp (RealVector.sub (lpHat, idx) - maxEta)
                                      val isDead = Real.== (RealVector.sub (tv, idx), tCur) andalso Vector.sub (ev, idx) = 1
                                      val c = Vector.sub (clIdx, idx)
                                      val xOff = idx * p
                                      val (s0Ref, x1A, x2A, g1A, xgA) =
                                        if isDead then (dS0, dX1, dX2, dG1, dXG)
                                        else (survS0, survX1, survX2, survG1, survXG)
                                      val () = s0Ref := !s0Ref + r
                                      val () = RealArray.update (g1A, c, RealArray.sub (g1A, c) + r)
                                      fun uA a =
                                        if a >= p then ()
                                        else
                                          let
                                            val rxa = r * RealVector.sub (xv, xOff + a)
                                            val () = RealArray.update (x1A, a, RealArray.sub (x1A, a) + rxa)
                                            val () = RealArray.update (xgA, a * nClusters + c,
                                              RealArray.sub (xgA, a * nClusters + c) + rxa)
                                            fun uB b =
                                              if b >= p then ()
                                              else
                                                (RealArray.update (x2A, a * p + b,
                                                   RealArray.sub (x2A, a * p + b) + rxa * RealVector.sub (xv, xOff + b));
                                                 uB (b + 1))
                                          in
                                            uB 0; uA (a + 1)
                                          end
                                    in
                                      uA 0
                                    end
                                  else ();
                                  accSub (q + 1)
                                end
                            val () = accSub stopStartPos
                            val survS0v = !survS0
                            val dS0v = !dS0
                            fun addStep (oneMinusC : real, wMult : real) =
                              let
                                val a0 = survS0v + oneMinusC * dS0v
                              in
                                if a0 > 0.0 then
                                  let
                                    val xBar = RealVector.tabulate (p, fn a =>
                                      (RealArray.sub (survX1, a) + oneMinusC * RealArray.sub (dX1, a)) / a0)
                                    val gBar = RealVector.tabulate (nClusters, fn c =>
                                      (RealArray.sub (survG1, c) + oneMinusC * RealArray.sub (dG1, c)) / a0)
                                    fun uA a =
                                      if a >= p then ()
                                      else
                                        let
                                          val xba = RealVector.sub (xBar, a)
                                          fun uB b =
                                            if b >= p then ()
                                            else
                                              let
                                                val dst = a * p + b
                                                val c2 = (RealArray.sub (survX2, dst) + oneMinusC * RealArray.sub (dX2, dst)) / a0
                                              in
                                                RealArray.update (ibbArr, dst,
                                                  RealArray.sub (ibbArr, dst) + wMult * (c2 - xba * RealVector.sub (xBar, b)));
                                                uB (b + 1)
                                              end
                                          fun uC c =
                                            if c >= nClusters then ()
                                            else
                                              let
                                                val dst = a * nClusters + c
                                                val cxg = (RealArray.sub (survXG, dst) + oneMinusC * RealArray.sub (dXG, dst)) / a0
                                              in
                                                RealArray.update (ibgArr, dst,
                                                  RealArray.sub (ibgArr, dst) + wMult * (cxg - xba * RealVector.sub (gBar, c)));
                                                uC (c + 1)
                                              end
                                        in
                                          uB 0; uC 0; uA (a + 1)
                                        end
                                    fun uG1 c =
                                      if c >= nClusters then ()
                                      else
                                        let
                                          val gc = RealVector.sub (gBar, c)
                                          fun uG2 d =
                                            if d >= nClusters then ()
                                            else
                                              let
                                                val dst = c * nClusters + d
                                                val v = (if c = d then gc else 0.0) - gc * RealVector.sub (gBar, d)
                                              in
                                                RealArray.update (iggArr, dst, RealArray.sub (iggArr, dst) + wMult * v);
                                                uG2 (d + 1)
                                              end
                                        in
                                          uG2 0; uG1 (c + 1)
                                        end
                                  in
                                    uA 0; uG1 0
                                  end
                                else ()
                              end
                          in
                            if useBreslow then addStep (1.0, Real.fromInt mJ)
                            else
                              let
                                fun ef ell =
                                  if ell >= mJ then ()
                                  else (addStep (Real.fromInt (mJ - ell) / Real.fromInt mJ, 1.0); ef (ell + 1))
                              in
                                ef 0
                              end
                          end
                        else ();
                        loopEv (gIdx + 1)
                      end
                in
                  loopEv 0
                end
              val _ =
                let fun l s = if s >= strCount then () else (procS s; l (s + 1))
                in l 0 end
              val _ =
                let
                  fun addPen c =
                    if c >= nClusters then ()
                    else
                      let
                        val dst = c * nClusters + c
                        val pen = nuHat * RealVector.sub (zFinal, c)
                      in
                        RealArray.update (iggArr, dst, RealArray.sub (iggArr, dst) + pen);
                        addPen (c + 1)
                      end
                in
                  addPen 0
                end
              val hggMat = T.fromRealVector ([nClusters, nClusters], RealArray.vector iggArr)
              val ibgVec = RealArray.vector ibgArr
              val ibgMat = T.fromRealVector ([p, nClusters], ibgVec)
              val igbMat = T.transpose2d ibgMat
              val xMat =
                (let val chol = L.cholesky {uplo = L.Lower} hggMat
                 in L.choleskySolve {uplo = L.Lower} (chol, igbMat) end)
                handle _ => #solution (L.lstsq {rcond = NONE} (hggMat, igbMat))
              val corrMat = Blas.matmul (ibgMat, xMat)
              val corrVec = T.toRealVector corrMat
              val schurSym = RealVector.tabulate (p * p, fn idx =>
                let
                  val a = idx div p
                  val b = idx mod p
                  val sAB = RealArray.sub (ibbArr, a * p + b) - RealVector.sub (corrVec, a * p + b)
                  val sBA = RealArray.sub (ibbArr, b * p + a) - RealVector.sub (corrVec, b * p + a)
                in
                  0.5 * (sAB + sBA)
                end)
              val (_, covSchur, _, _) = solveSymPsdSystem (p, schurSym, RealVector.tabulate (p, fn _ => 0.0))
            in
              covSchur
            end

        val lrtFrailty = Real.max (0.0, 2.0 * (margLlHat - margLlZero))
        (* Mixture 0.5*chi2_0 + 0.5*chi2_1 p-value for boundary variance parameter theta >= 0 *)
        val lrtFrailtyP =
          if lrtFrailty <= 0.0 then 1.0
          else 0.5 * chiSqUpperP (lrtFrailty, 1)
      in
        {
          n = n,
          p = p,
          nEvents = nEvents,
          nClusters = nClusters,
          featureNames = fNames,
          beta = #beta coxHat,
          cov = covHat,
          alpha = alpha,
          theta = thetaHat,
          thetaSe = thetaSe,
          logLik = #logLik coxHat,
          marginalLogLik = margLlHat,
          lrtFrailtyStat = lrtFrailty,
          lrtFrailtyPValue = lrtFrailtyP,
          dfEff = dfEff,
          iterations = emIters,
          converged = #converged coxHat,
          clusterLabels = clLabels,
          frailties = zFinal,
          logFrailties = logZFinal
        }
      end)

  fun frailtyCoefTable (fit : frailty_fit) =
    buildCoefTable (#p fit, #featureNames fit, #beta fit, #cov fit, Vector.tabulate (#p fit, fn _ => false), #alpha fit)

  fun frailtyParams (fit : frailty_fit) = T.fromRealVector ([#p fit], #beta fit)
  fun frailtyCovParams (fit : frailty_fit) = T.fromRealVector ([#p fit, #p fit], #cov fit)
  fun frailtySummary (fit : frailty_fit) =
    {
      n = #n fit,
      nEvents = #nEvents fit,
      nClusters = #nClusters fit,
      theta = #theta fit,
      thetaSe = #thetaSe fit,
      logLik = #logLik fit,
      marginalLogLik = #marginalLogLik fit,
      lrtFrailtyStat = #lrtFrailtyStat fit,
      lrtFrailtyPValue = #lrtFrailtyPValue fit,
      dfEff = #dfEff fit,
      iterations = #iterations fit,
      converged = #converged fit
    }

  fun frailtyTerms (fit : frailty_fit) =
    {
      clusterLabels = T.fromVector D.i64 ([#nClusters fit], #clusterLabels fit),
      frailties = T.fromRealVector ([#nClusters fit], #frailties fit),
      logFrailties = T.fromRealVector ([#nClusters fit], #logFrailties fit)
    }

  (* ---- Actuarial Life Tables (`G12AA`) ---- *)

  type life_table_row = {
    lower : real,
    upper : real,
    width : real,
    nEnter : real,
    nWithdraw : real,
    nDeath : real,
    nEffective : real,
    mortality : real,
    survivalProb : real,
    cumSurvival : real,
    se : real,
    ciLo : real,
    ciHi : real,
    density : real,
    hazard : real,
    hazardSe : real
  }

  type life_table_fit = {
    rows : life_table_row vector,
    nTotal : real,
    nDeaths : real,
    nWithdrawals : real,
    median : real option,
    confLevel : real
  }

  fun lifeTableFromCounts {
    breaks : RealVector.vector,
    nEnter0 : real,
    nWithdraw : RealVector.vector,
    nDeath : RealVector.vector,
    confLevel : real
  } : life_table_fit =
    StatsInternal.translateBoundary (fn () =>
      let
        val m = RealVector.length nDeath
        val () =
          if m < 1 then
            StatsError.fail (StatsError.EmptyData, "Survival.lifeTableFromCounts: requires at least 1 interval")
          else if RealVector.length nWithdraw <> m orelse RealVector.length breaks <> m + 1 then
            StatsError.fail (StatsError.ShapeMismatch,
              "Survival.lifeTableFromCounts: breaks must have length m + 1 and nWithdraw/nDeath length m")
          else if not (Real.isFinite nEnter0) orelse nEnter0 <= 0.0 then
            StatsError.fail (StatsError.InvalidInput, "Survival.lifeTableFromCounts: nEnter0 must be finite and > 0")
          else if not (Real.isFinite confLevel) orelse confLevel <= 0.0 orelse confLevel >= 1.0 then
            StatsError.fail (StatsError.InvalidConfig, "Survival.lifeTableFromCounts: confLevel must lie in (0, 1)")
          else ()
        val () =
          let
            fun chk i =
              if i >= m then ()
              else
                let
                  val b0 = RealVector.sub (breaks, i)
                  val b1 = RealVector.sub (breaks, i + 1)
                  val w = RealVector.sub (nWithdraw, i)
                  val d = RealVector.sub (nDeath, i)
                in
                  if Real.isNan b0 orelse Real.isNan b1 orelse b0 >= b1 then
                    StatsError.fail (StatsError.InvalidInput, "Survival.lifeTableFromCounts: breaks must be strictly increasing")
                  else if not (Real.isFinite w) orelse w < 0.0 orelse not (Real.isFinite d) orelse d < 0.0 then
                    StatsError.fail (StatsError.InvalidInput, "Survival.lifeTableFromCounts: counts must be finite and >= 0")
                  else chk (i + 1)
                end
          in chk 0 end
        val zCrit = Dist.quantile (Dist.Normal {mu = 0.0, sigma = 1.0}) (0.5 + 0.5 * confLevel)
        fun clampP p = if p < 0.0 then 0.0 else if p > 1.0 then 1.0 else p
        fun build (j : int, nEnt : real, cumS : real, greenSum : real, totD : real, totW : real, acc : life_table_row list) =
          if j >= m then (Vector.fromList (List.rev acc), totD, totW)
          else
            let
              val lo = RealVector.sub (breaks, j)
              val hi = RealVector.sub (breaks, j + 1)
              val width = hi - lo
              val wj = RealVector.sub (nWithdraw, j)
              val dj = RealVector.sub (nDeath, j)
              val () =
                if dj + wj > nEnt + 1.0e~9 then
                  StatsError.fail (StatsError.InvalidInput,
                    "Survival.lifeTableFromCounts: deaths + withdrawals exceed individuals entering interval")
                else ()
              val nEff = Real.max (0.0, nEnt - 0.5 * wj)
              val qj = if nEff <= 0.0 then 0.0 else clampP (dj / nEff)
              val pj = 1.0 - qj
              val seStart = cumS * Math.sqrt (Real.max (0.0, greenSum))
              val (ciLo, ciHi) =
                if cumS <= 0.0 then (0.0, 0.0)
                else if cumS >= 1.0 orelse seStart <= 1.0e~15 then (cumS, cumS)
                else
                  let
                    val logS = Math.ln cumS
                    val seLogLog = seStart / Real.max (1.0e~15, cumS * Real.abs logS)
                    val loC = Math.pow (cumS, Math.exp (zCrit * seLogLog))
                    val hiC = Math.pow (cumS, Math.exp (~zCrit * seLogLog))
                  in (clampP loC, clampP hiC) end
              val dens = if Real.isFinite width andalso width > 0.0 then cumS * qj / width else 0.0
              val hazDen = nEff - 0.5 * dj
              val haz =
                if Real.isFinite width andalso width > 0.0 andalso hazDen > 0.0 then dj / (width * hazDen)
                else 0.0
              val hazSe =
                if Real.isFinite width andalso width > 0.0 andalso haz > 0.0 andalso nEff > 0.0 then
                  let val h2 = 0.25 * width * width * haz * haz
                  in haz * Math.sqrt (Real.max (0.0, 1.0 - h2) / Real.max (1.0e~15, nEff * qj)) end
                else 0.0
              val row : life_table_row = {
                lower = lo,
                upper = hi,
                width = width,
                nEnter = nEnt,
                nWithdraw = wj,
                nDeath = dj,
                nEffective = nEff,
                mortality = qj,
                survivalProb = pj,
                cumSurvival = cumS,
                se = seStart,
                ciLo = ciLo,
                ciHi = ciHi,
                density = dens,
                hazard = haz,
                hazardSe = hazSe
              }
              val nextCumS = cumS * pj
              val nextGreen =
                if nEff > 0.0 andalso pj > 1.0e~15 then greenSum + qj / (nEff * pj)
                else greenSum
              val nextEnt = Real.max (0.0, nEnt - dj - wj)
            in
              build (j + 1, nextEnt, nextCumS, nextGreen, totD + dj, totW + wj, row :: acc)
            end
        val (rows, totD, totW) = build (0, nEnter0, 1.0, 0.0, 0.0, 0.0, [])
        (* Linear interpolation of median survival time where S(t) crosses 0.5 *)
        val medianOpt =
          let
            fun scan j =
              if j >= m then NONE
              else
                let
                  val r = Vector.sub (rows, j)
                  val sStart = #cumSurvival r
                  val sEnd = sStart * #survivalProb r
                in
                  if sStart >= 0.5 andalso sEnd <= 0.5 then
                    if Real.abs (sStart - sEnd) <= 1.0e~15 orelse not (Real.isFinite (#width r)) then SOME (#lower r)
                    else SOME (#lower r + ((sStart - 0.5) / (sStart - sEnd)) * #width r)
                  else scan (j + 1)
                end
          in scan 0 end
      in
        {
          rows = rows,
          nTotal = nEnter0,
          nDeaths = totD,
          nWithdrawals = totW,
          median = medianOpt,
          confLevel = confLevel
        }
      end)

  fun lifeTable {time : Tensor.f64, event : Tensor.i64, breaks : RealVector.vector, confLevel : real} : life_table_fit =
    StatsInternal.translateBoundary (fn () =>
      let
        val n =
          case T.shape time of
            [k] => k
          | _ => StatsError.fail (StatsError.ShapeMismatch, "Survival.lifeTable: time must be 1-D")
        val () =
          if n < 1 then StatsError.fail (StatsError.EmptyData, "Survival.lifeTable: empty time vector")
          else
            case T.shape event of
              [k] => if k = n then () else StatsError.fail (StatsError.ShapeMismatch, "Survival.lifeTable: event length <> time length")
            | _ => StatsError.fail (StatsError.ShapeMismatch, "Survival.lifeTable: event must be 1-D")
        val m = RealVector.length breaks - 1
        val () =
          if m < 1 then StatsError.fail (StatsError.InvalidInput, "Survival.lifeTable: breaks must contain at least 2 points")
          else ()
        val () =
          let
            fun chk i =
              if i >= m then ()
              else if Real.isNan (RealVector.sub (breaks, i)) orelse Real.isNan (RealVector.sub (breaks, i + 1))
                      orelse RealVector.sub (breaks, i) >= RealVector.sub (breaks, i + 1) then
                StatsError.fail (StatsError.InvalidInput, "Survival.lifeTable: breaks must be strictly increasing")
              else chk (i + 1)
          in chk 0 end
        val tRv = T.toRealVector (T.contiguous time)
        val eVec = T.toVector (T.contiguous event)
        val dArr = RealArray.array (m, 0.0)
        val wArr = RealArray.array (m, 0.0)
        val b0 = RealVector.sub (breaks, 0)
        fun binOf (t : real) : int option =
          if t < b0 then NONE
          else
            let
              fun lp j =
                if j >= m then NONE
                else if t < RealVector.sub (breaks, j + 1) then SOME j
                else lp (j + 1)
            in lp 0 end
        val () =
          let
            fun iLp i =
              if i >= n then ()
              else
                let
                  val ti = RealVector.sub (tRv, i)
                  val ei = Int64.toInt (Vector.sub (eVec, i))
                  val () =
                    if not (Real.isFinite ti) then
                      StatsError.fail (StatsError.NonFiniteInput, "Survival.lifeTable: non-finite time")
                    else if ei <> 0 andalso ei <> 1 then
                      StatsError.fail (StatsError.InvalidInput, "Survival.lifeTable: event must be 0 or 1")
                    else ()
                in
                  case binOf ti of
                    NONE => iLp (i + 1)
                  | SOME bIdx => (
                      if ei = 1 then RealArray.update (dArr, bIdx, RealArray.sub (dArr, bIdx) + 1.0)
                      else RealArray.update (wArr, bIdx, RealArray.sub (wArr, bIdx) + 1.0);
                      iLp (i + 1)
                    )
                end
          in iLp 0 end
        (* Individuals entering at breaks[0] are all observations with time >= breaks[0] *)
        val nEnt0 =
          let
            fun lp (i, c) =
              if i >= n then Real.fromInt c
              else lp (i + 1, if RealVector.sub (tRv, i) >= b0 then c + 1 else c)
          in lp (0, 0) end
      in
        lifeTableFromCounts {
          breaks = breaks,
          nEnter0 = nEnt0,
          nWithdraw = RealArray.vector wArr,
          nDeath = RealArray.vector dArr,
          confLevel = confLevel
        }
      end)
end
