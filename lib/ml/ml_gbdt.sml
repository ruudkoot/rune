(* Histogram and exact gradient-boosted decision trees (`HistGbdtClassifier`,
   `HistGbdtRegressor`, `HistGbdtRanker`) with 2nd-order Newton leaf weights,
   depth-wise and leaf-wise growth, native `NaN` and categorical splits,
   monotonic and interaction constraints, and LambdaMART ranking.

   Implements: ML_GBDT *)
structure MlGbdt :> ML_GBDT =
struct
  datatype split_method = Hist of {maxBins : int} | Exact
  datatype growth_policy = DepthWise | LeafWise of {maxLeaves : int}
  datatype loss_fn =
      SquaredError
    | AbsoluteError
    | Huber of real
    | Quantile of real
    | Poisson
    | LogLoss
    | MultiSoftmax
    | LambdaRank

  type tree_node = {
    feature : int,
    threshold : real,
    catLeft : int list option,
    defaultLeft : bool,
    leftChild : int,
    rightChild : int,
    gain : real,
    cover : real,
    value : real
  }

  type gbdt_tree = {nodes : tree_node vector}

  type config = {
    nEstimators : int,
    learningRate : real,
    maxDepth : int,
    growth : growth_policy,
    splitMethod : split_method,
    minChildWeight : real,
    minSamplesLeaf : int,
    regLambda : real,
    regAlpha : real,
    minSplitGain : real,
    subsample : real,
    colsampleByTree : real,
    colsampleByLevel : real,
    categoricalFeatures : int list,
    monotonicConstraints : int vector option,
    interactionConstraints : int list list option,
    earlyStoppingRounds : int option,
    valFraction : real,
    seed : Word64.word
  }

  type classifier_model = {
    classes : Tensor.i64,
    baseScores : real vector,
    trees : gbdt_tree vector,
    nFeatures : int,
    learningRate : real,
    isBinary : bool
  }

  type regressor_model = {
    baseScore : real,
    trees : gbdt_tree vector,
    nFeatures : int,
    learningRate : real,
    loss : loss_fn
  }

  type ranker_model = {
    baseScore : real,
    trees : gbdt_tree vector,
    nFeatures : int,
    learningRate : real
  }

  val defaultConfig : config = {
    nEstimators = 100,
    learningRate = 0.1,
    maxDepth = 6,
    growth = DepthWise,
    splitMethod = Hist {maxBins = 256},
    minChildWeight = 1.0,
    minSamplesLeaf = 1,
    regLambda = 1.0,
    regAlpha = 0.0,
    minSplitGain = 0.0,
    subsample = 1.0,
    colsampleByTree = 1.0,
    colsampleByLevel = 1.0,
    categoricalFeatures = [],
    monotonicConstraints = NONE,
    interactionConstraints = NONE,
    earlyStoppingRounds = NONE,
    valFraction = 0.1,
    seed = 0w42
  }

  val leafFeature : int = ~1
  val leafChild : int = ~1
  val catMissing : int = ~1
  val maxCatIdLimit : int = 1000000

  (* ---- Small Helpers & Sorting ---- *)

  fun bsearchI64 (v : Int64.int vector, x : Int64.int) : int =
    let
      fun go (lo, hi) =
        if lo > hi then ~1
        else
          let
            val mid = lo + (hi - lo) div 2
          in
            case Int64.compare (x, Vector.sub (v, mid)) of
              EQUAL => mid
            | LESS => go (lo, mid - 1)
            | GREATER => go (mid + 1, hi)
          end
    in
      go (0, Vector.length v - 1)
    end

  fun bsearchInt (v : int vector, x : int) : bool =
    let
      fun go (lo, hi) =
        if lo > hi then false
        else
          let
            val mid = lo + (hi - lo) div 2
          in
            case Int.compare (x, Vector.sub (v, mid)) of
              EQUAL => true
            | LESS => go (lo, mid - 1)
            | GREATER => go (mid + 1, hi)
          end
    in
      go (0, Vector.length v - 1)
    end

  fun softplus (z : real) : real =
    if z >= 0.0 then z + Math.ln (1.0 + Math.exp (~z))
    else Math.ln (1.0 + Math.exp z)

  fun sigmoid (z : real) : real =
    if z >= 0.0 then 1.0 / (1.0 + Math.exp (~z))
    else
      let val e = Math.exp z
      in e / (1.0 + e) end

  fun safeExp (z : real) : real =
    Math.exp (Real.max (~100.0, Real.min (100.0, z)))

  fun safeMidpoint (a : real, b : real) : real =
    let val m = 0.5 * a + 0.5 * b
    in if not (Real.isFinite m) orelse m >= b orelse m < a then a else m end

  fun clampInterval (v : real, lo : real, hi : real) : real =
    let val v1 = if v < lo then lo else v
    in if v1 > hi then hi else v1 end

  fun log2 (x : real) : real =
    Math.ln x / Math.ln 2.0

  fun sortRealArray (arr : RealArray.array, n : int) : unit =
    if n <= 1 then ()
    else
      let
        val tmp = RealArray.array (n, 0.0)
        fun ins (lo, hi) =
          let
            fun lp i =
              if i > hi then ()
              else
                let
                  val key = RealArray.sub (arr, i)
                  fun shift j =
                    if j <= lo then RealArray.update (arr, lo, key)
                    else
                      let val v = RealArray.sub (arr, j - 1)
                      in
                        if v > key then
                          (RealArray.update (arr, j, v); shift (j - 1))
                        else RealArray.update (arr, j, key)
                      end
                in
                  shift i; lp (i + 1)
                end
          in
            lp (lo + 1)
          end
        fun merge (lo, mid, hi) =
          let
            fun copy i =
              if i > hi then ()
              else (RealArray.update (tmp, i, RealArray.sub (arr, i)); copy (i + 1))
            val () = copy lo
            fun lp (i, j, k) =
              if k > hi then ()
              else if i > mid then
                (RealArray.update (arr, k, RealArray.sub (tmp, j)); lp (i, j + 1, k + 1))
              else if j > hi then
                (RealArray.update (arr, k, RealArray.sub (tmp, i)); lp (i + 1, j, k + 1))
              else
                let
                  val vi = RealArray.sub (tmp, i)
                  val vj = RealArray.sub (tmp, j)
                in
                  if vi <= vj then
                    (RealArray.update (arr, k, vi); lp (i + 1, j, k + 1))
                  else
                    (RealArray.update (arr, k, vj); lp (i, j + 1, k + 1))
                end
          in
            lp (lo, mid + 1, lo)
          end
        fun msort (lo, hi) =
          if hi - lo <= 16 then ins (lo, hi)
          else
            let val mid = lo + (hi - lo) div 2
            in
              msort (lo, mid);
              msort (mid + 1, hi);
              if RealArray.sub (arr, mid) <= RealArray.sub (arr, mid + 1) then ()
              else merge (lo, mid, hi)
            end
      in
        msort (0, n - 1)
      end

  fun sortIntSlice (cmp : int * int -> order) (arr : int array, lo0 : int, hi0 : int) (tmp : int array) : unit =
    let
      val len = hi0 - lo0 + 1
    in
      if len <= 1 then ()
      else
        let
          fun ins (lo, hi) =
            let
              fun lp i =
                if i > hi then ()
                else
                  let
                    val key = Array.sub (arr, i)
                    fun shift j =
                      if j <= lo then Array.update (arr, lo, key)
                      else
                        let val v = Array.sub (arr, j - 1)
                        in
                          if cmp (v, key) = GREATER then
                            (Array.update (arr, j, v); shift (j - 1))
                          else Array.update (arr, j, key)
                        end
                  in
                    shift i; lp (i + 1)
                  end
            in
              lp (lo + 1)
            end
          fun merge (lo, mid, hi) =
            let
              fun copy i =
                if i > hi then ()
                else (Array.update (tmp, i, Array.sub (arr, i)); copy (i + 1))
              val () = copy lo
              fun lp (i, j, k) =
                if k > hi then ()
                else if i > mid then
                  (Array.update (arr, k, Array.sub (tmp, j)); lp (i, j + 1, k + 1))
                else if j > hi then
                  (Array.update (arr, k, Array.sub (tmp, i)); lp (i + 1, j, k + 1))
                else
                  let
                    val vi = Array.sub (tmp, i)
                    val vj = Array.sub (tmp, j)
                  in
                    if cmp (vi, vj) <> GREATER then
                      (Array.update (arr, k, vi); lp (i + 1, j, k + 1))
                    else
                      (Array.update (arr, k, vj); lp (i, j + 1, k + 1))
                  end
            in
              lp (lo, mid + 1, lo)
            end
          fun msort (lo, hi) =
            if hi - lo <= 16 then ins (lo, hi)
            else
              let val mid = lo + (hi - lo) div 2
              in
                msort (lo, mid);
                msort (mid + 1, hi);
                if cmp (Array.sub (arr, mid), Array.sub (arr, mid + 1)) <> GREATER then ()
                else merge (lo, mid, hi)
              end
        in
          msort (lo0, hi0)
        end
    end

  fun weightedQuantile (alpha : real, vals : RealVector.vector, weights : RealVector.vector,
                        samples : int array, lo : int, hi : int) : real =
    let
      val m = hi - lo
    in
      if m <= 0 then 0.0
      else if m = 1 then RealVector.sub (vals, Array.sub (samples, lo))
      else
        let
          val idxs = Array.tabulate (m, fn k => Array.sub (samples, lo + k))
          val tmp = Array.array (m, 0)
          val () = sortIntSlice (fn (a, b) =>
            Real.compare (RealVector.sub (vals, a), RealVector.sub (vals, b))) (idxs, 0, m - 1) tmp
          fun totW (k, acc) =
            if k >= m then acc
            else totW (k + 1, acc + RealVector.sub (weights, Array.sub (idxs, k)))
          val wSum = totW (0, 0.0)
        in
          if wSum <= 0.0 then
            RealVector.sub (vals, Array.sub (idxs, m div 2))
          else if alpha <= 0.0 then
            RealVector.sub (vals, Array.sub (idxs, 0))
          else if alpha >= 1.0 then
            RealVector.sub (vals, Array.sub (idxs, m - 1))
          else
            let
              val target = alpha * wSum
              fun nextPosWeight j =
                if j >= m then NONE
                else
                  let val jIdx = Array.sub (idxs, j)
                  in
                    if RealVector.sub (weights, jIdx) > 0.0 then SOME (RealVector.sub (vals, jIdx))
                    else nextPosWeight (j + 1)
                  end
              fun scan (k, cw) =
                let
                  val idx = Array.sub (idxs, k)
                  val wk = RealVector.sub (weights, idx)
                  val cw' = cw + wk
                in
                  if k >= m - 1 then RealVector.sub (vals, idx)
                  else if wk <= 0.0 then scan (k + 1, cw)
                  else if cw' > target then RealVector.sub (vals, idx)
                  else if Real.== (cw', target) then
                    if Real.== (alpha, 0.5) then
                      (case nextPosWeight (k + 1) of
                         SOME vNext => 0.5 * RealVector.sub (vals, idx) + 0.5 * vNext
                       | NONE => RealVector.sub (vals, idx))
                    else
                      RealVector.sub (vals, idx)
                  else scan (k + 1, cw')
                end
            in
              scan (0, 0.0)
            end
        end
    end

  fun sampleWithoutReplacement (n : int, k : int, g0 : Random.gen) : int vector * Random.gen =
    if k >= n then
      (Vector.tabulate (n, fn i => i), g0)
    else
      let
        val arr = Array.tabulate (n, fn i => i)
        fun lp (i, g) =
          if i >= k then g
          else
            let
              val (w, g') = Random.below (Word64.fromInt (n - i)) g
              val j = i + Word64.toInt w
              val tmp = Array.sub (arr, i)
            in
              Array.update (arr, i, Array.sub (arr, j));
              Array.update (arr, j, tmp);
              lp (i + 1, g')
            end
        val gOut = lp (0, g0)
      in
        (Vector.tabulate (k, fn i => Array.sub (arr, i)), gOut)
      end

  fun sampleSubsetFromVec (src : int vector, k : int, g0 : Random.gen) : int vector * Random.gen =
    let
      val m = Vector.length src
    in
      if k >= m then (src, g0)
      else
        let
          val (picks, g1) = sampleWithoutReplacement (m, k, g0)
        in
          (Vector.map (fn idx => Vector.sub (src, idx)) picks, g1)
        end
    end

  (* ---- Config & Loss Validation ---- *)

  fun validateRegressionLoss (loss : loss_fn) : unit =
    case loss of
      SquaredError => ()
    | AbsoluteError => ()
    | Huber delta =>
        if not (Real.isFinite delta) orelse delta <= 0.0 then
          MlError.fail (MlError.InvalidConfig, "Huber delta must be finite and > 0")
        else ()
    | Quantile alpha =>
        if not (Real.isFinite alpha) orelse alpha < 0.0 orelse alpha > 1.0 then
          MlError.fail (MlError.InvalidConfig, "Quantile alpha must be finite in [0, 1]")
        else ()
    | Poisson => ()
    | LogLoss =>
        MlError.fail (MlError.InvalidConfig, "LogLoss is a classification loss, not valid for fitRegressor")
    | MultiSoftmax =>
        MlError.fail (MlError.InvalidConfig, "MultiSoftmax is a classification loss, not valid for fitRegressor")
    | LambdaRank =>
        MlError.fail (MlError.InvalidConfig, "LambdaRank is a ranking loss, not valid for fitRegressor")

  type validated_cfg = {
    isCat : bool vector,
    mono : int vector option,
    interMasks : bool vector vector option,
    nInterGroups : int,
    maxLeaves : int,
    isLeafWise : bool,
    maxNumBins : int,
    isHist : bool
  }

  fun validateConfig (cfg : config, nFeatures : int, needValFrac : bool) : validated_cfg =
    let
      val lim = MlError.defaultLimits
      val () =
        if #nEstimators cfg < 1 then
          MlError.fail (MlError.InvalidConfig, "nEstimators must be >= 1")
        else if #nEstimators cfg > #maxTrees lim then
          MlError.fail (MlError.LimitExceeded, "nEstimators exceeds maxTrees")
        else if not (Real.isFinite (#learningRate cfg)) orelse #learningRate cfg <= 0.0 then
          MlError.fail (MlError.InvalidConfig, "learningRate must be finite and > 0")
        else if #maxDepth cfg < 0 then
          MlError.fail (MlError.InvalidConfig, "maxDepth must be >= 0")
        else if #maxDepth cfg > #maxTreeDepth lim then
          MlError.fail (MlError.LimitExceeded, "maxDepth exceeds maxTreeDepth")
        else if not (Real.isFinite (#minChildWeight cfg)) orelse #minChildWeight cfg < 0.0 then
          MlError.fail (MlError.InvalidConfig, "minChildWeight must be finite and >= 0")
        else if #minSamplesLeaf cfg < 1 then
          MlError.fail (MlError.InvalidConfig, "minSamplesLeaf must be >= 1")
        else if not (Real.isFinite (#regLambda cfg)) orelse #regLambda cfg < 0.0 then
          MlError.fail (MlError.InvalidConfig, "regLambda must be finite and >= 0")
        else if not (Real.isFinite (#regAlpha cfg)) orelse #regAlpha cfg < 0.0 then
          MlError.fail (MlError.InvalidConfig, "regAlpha must be finite and >= 0")
        else if not (Real.isFinite (#minSplitGain cfg)) orelse #minSplitGain cfg < 0.0 then
          MlError.fail (MlError.InvalidConfig, "minSplitGain must be finite and >= 0")
        else if not (Real.isFinite (#subsample cfg)) orelse #subsample cfg <= 0.0 orelse #subsample cfg > 1.0 then
          MlError.fail (MlError.InvalidConfig, "subsample must be finite in (0, 1]")
        else if not (Real.isFinite (#colsampleByTree cfg)) orelse #colsampleByTree cfg <= 0.0 orelse #colsampleByTree cfg > 1.0 then
          MlError.fail (MlError.InvalidConfig, "colsampleByTree must be finite in (0, 1]")
        else if not (Real.isFinite (#colsampleByLevel cfg)) orelse #colsampleByLevel cfg <= 0.0 orelse #colsampleByLevel cfg > 1.0 then
          MlError.fail (MlError.InvalidConfig, "colsampleByLevel must be finite in (0, 1]")
        else ()
      val (isLeafWise, maxLeaves) =
        case #growth cfg of
          DepthWise => (false, 0)
        | LeafWise {maxLeaves = ml} =>
            if ml < 2 then
              MlError.fail (MlError.InvalidConfig, "LeafWise maxLeaves must be >= 2")
            else if ml > (#maxNodes lim + 1) div 2 then
              MlError.fail (MlError.LimitExceeded, "LeafWise maxLeaves exceeds maxNodes")
            else (true, ml)
      val (isHist, maxNumBins) =
        case #splitMethod cfg of
          Exact => (false, 0)
        | Hist {maxBins} =>
            if maxBins < 2 then
              MlError.fail (MlError.InvalidConfig, "Hist maxBins must be >= 2")
            else if maxBins > #maxBins lim then
              MlError.fail (MlError.LimitExceeded, "Hist maxBins exceeds maxBins limit")
            else (true, Int.min (255, maxBins))
      val () =
        case #earlyStoppingRounds cfg of
          NONE => ()
        | SOME r =>
            if r < 1 then
              MlError.fail (MlError.InvalidConfig, "earlyStoppingRounds must be >= 1")
            else if needValFrac andalso
                    (not (Real.isFinite (#valFraction cfg)) orelse #valFraction cfg <= 0.0 orelse #valFraction cfg >= 1.0) then
              MlError.fail (MlError.InvalidConfig, "valFraction must be finite in (0, 1)")
            else ()
      val catArr = Array.array (nFeatures, false)
      val () =
        List.app (fn f =>
          if f < 0 orelse f >= nFeatures then
            MlError.fail (MlError.InvalidConfig,
              "categorical feature index " ^ Int.toString f ^ " out of bounds [0, " ^ Int.toString nFeatures ^ ")")
          else
            Array.update (catArr, f, true)) (#categoricalFeatures cfg)
      val isCat = Array.vector catArr
      val mono =
        case #monotonicConstraints cfg of
          NONE => NONE
        | SOME mv =>
            if Vector.length mv <> nFeatures then
              MlError.fail (MlError.ShapeMismatch,
                "monotonicConstraints length " ^ Int.toString (Vector.length mv) ^
                " does not match nFeatures " ^ Int.toString nFeatures)
            else
              let
                fun chk i =
                  if i >= nFeatures then ()
                  else
                    let val m = Vector.sub (mv, i)
                    in
                      if m <> ~1 andalso m <> 0 andalso m <> 1 then
                        MlError.fail (MlError.InvalidConfig,
                          "monotonicConstraints entries must be ~1, 0, or 1")
                      else chk (i + 1)
                    end
              in
                chk 0;
                SOME mv
              end
      val (interMasks, nInterGroups) =
        case #interactionConstraints cfg of
          NONE => (NONE, 0)
        | SOME groups =>
            let
              val ng = List.length groups
              val featGroupArr = Array.tabulate (nFeatures, fn _ => Array.array (ng, false))
              fun fillGroup (gIdx, grp) =
                (if List.null grp then
                   MlError.fail (MlError.InvalidConfig, "interactionConstraints group must be non-empty")
                 else ();
                 List.app (fn f =>
                   if f < 0 orelse f >= nFeatures then
                     MlError.fail (MlError.InvalidConfig,
                       "interactionConstraints feature index " ^ Int.toString f ^ " out of bounds")
                   else
                     Array.update (Array.sub (featGroupArr, f), gIdx, true)) grp)
              fun lpG (gIdx, rest) =
                case rest of
                  [] => ()
                | grp :: gs => (fillGroup (gIdx, grp); lpG (gIdx + 1, gs))
              val () = lpG (0, groups)
              val vecs = Vector.tabulate (nFeatures, fn f => Array.vector (Array.sub (featGroupArr, f)))
            in
              (SOME vecs, ng)
            end
    in
      {
        isCat = isCat,
        mono = mono,
        interMasks = interMasks,
        nInterGroups = nInterGroups,
        maxLeaves = maxLeaves,
        isLeafWise = isLeafWise,
        maxNumBins = maxNumBins,
        isHist = isHist
      }
    end

  (* ---- Feature Column Preparation & Quantile Sketch Binning ---- *)

  type hist_feature = {
    cuts : RealVector.vector,
    nBins : int,
    hasFinite : bool,
    maxFinite : real,
    bins : Word8Array.array
  }

  type prepared_data = {
    n : int,
    p : int,
    cols : RealVector.vector vector,
    isCat : bool vector,
    catCols : int vector option vector,
    catMaxIds : int vector,
    histFeats : hist_feature option vector
  }

  fun findBin (cuts : RealVector.vector, v : real) : int =
    let
      val m = RealVector.length cuts
      fun go (lo, hi) =
        if lo >= hi then lo
        else
          let val mid = lo + (hi - lo) div 2
          in
            if v <= RealVector.sub (cuts, mid) then go (lo, mid)
            else go (mid + 1, hi)
          end
    in
      go (0, m)
    end

  fun buildQuantileCuts (col : RealVector.vector, n : int, maxNumBins : int)
      : RealVector.vector * bool * real =
    let
      val sketchCap = 65536
      val stride = if n > sketchCap then Int.max (1, n div sketchCap) else 1
      val bufCap = if n > sketchCap then (n + stride - 1) div stride else n
      val finBuf = RealArray.array (bufCap, 0.0)
      fun collect (i, cnt) =
        if i >= n then cnt
        else
          let val v = RealVector.sub (col, i)
          in
            if Real.isNan v then collect (i + stride, cnt)
            else (RealArray.update (finBuf, cnt, v); collect (i + stride, cnt + 1))
          end
      val m0 = collect (0, 0)
      val (m, finArr) =
        if m0 = 0 andalso stride > 1 then
          (* Fallback full scan if strided sample happened to hit only NaNs *)
          let
            val fullBuf = RealArray.array (Int.min (n, sketchCap), 0.0)
            fun colAll (i, cnt) =
              if i >= n orelse cnt >= sketchCap then cnt
              else
                let val v = RealVector.sub (col, i)
                in
                  if Real.isNan v then colAll (i + 1, cnt)
                  else (RealArray.update (fullBuf, cnt, v); colAll (i + 1, cnt + 1))
                end
          in
            (colAll (0, 0), fullBuf)
          end
        else (m0, finBuf)
    in
      if m = 0 then (RealVector.fromList [], false, 0.0)
      else
        let
          val () = sortRealArray (finArr, m)
          (* Exact maxFinite across entire column *)
          fun exactMax (i, mx, has) =
            if i >= n then mx
            else
              let val v = RealVector.sub (col, i)
              in
                if Real.isNan v then exactMax (i + 1, mx, has)
                else if not has orelse v > mx then exactMax (i + 1, v, true)
                else exactMax (i + 1, mx, has)
              end
          val maxFin = exactMax (0, 0.0, false)
          (* Count unique values up to maxNumBins + 1 *)
          fun collectUniq (i, prev, accRev, uCnt) =
            if i >= m then (uCnt, List.rev accRev)
            else
              let val v = RealArray.sub (finArr, i)
              in
                if v > prev then
                  if uCnt >= maxNumBins then (uCnt + 1, [])
                  else collectUniq (i + 1, v, v :: accRev, uCnt + 1)
                else collectUniq (i + 1, prev, accRev, uCnt)
              end
          val firstV = RealArray.sub (finArr, 0)
          val (uCnt, uniqs) = collectUniq (1, firstV, [firstV], 1)
        in
          if uCnt <= 1 then
            (RealVector.fromList [], true, maxFin)
          else if uCnt <= maxNumBins then
            let
              fun makeMids (xs, accRev) =
                case xs of
                  a :: (b :: rest) => makeMids (b :: rest, safeMidpoint (a, b) :: accRev)
                | _ => List.rev accRev
            in
              (RealVector.fromList (makeMids (uniqs, [])), true, maxFin)
            end
          else
            let
              fun pickThresholds (q, prevThrOpt, accRev) =
                if q >= maxNumBins then List.rev accRev
                else
                  let
                    val idx = Int.max (1, Int.min (m - 1, (q * m) div maxNumBins))
                    val a = RealArray.sub (finArr, idx - 1)
                    val b = RealArray.sub (finArr, idx)
                    fun nextDistinct j =
                      if j >= m then NONE
                      else
                        let val vj = RealArray.sub (finArr, j)
                        in if vj > a then SOME (safeMidpoint (a, vj)) else nextDistinct (j + 1) end
                    val thrOpt =
                      if a < b then SOME (safeMidpoint (a, b))
                      else nextDistinct (idx + 1)
                  in
                    case thrOpt of
                      NONE => pickThresholds (q + 1, prevThrOpt, accRev)
                    | SOME thr =>
                        (case prevThrOpt of
                           SOME pt =>
                             if thr > pt then pickThresholds (q + 1, SOME thr, thr :: accRev)
                             else pickThresholds (q + 1, prevThrOpt, accRev)
                         | NONE => pickThresholds (q + 1, SOME thr, thr :: accRev))
                  end
            in
              (RealVector.fromList (pickThresholds (1, NONE, [])), true, maxFin)
            end
        end
    end

  fun prepareData (x : Tensor.f64, vcfg : validated_cfg) : prepared_data =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val cols = Vector.tabulate (p, fn f =>
        RealVector.tabulate (n, fn i => RealVector.sub (xv, i * p + f)))
      val isCat = #isCat vcfg
      val catArr = Array.array (p, NONE : int vector option)
      val catMaxArr = Array.array (p, ~1)
      val histArr = Array.array (p, NONE : hist_feature option)
      fun prepFeat f =
        if f >= p then ()
        else
          let val col = Vector.sub (cols, f)
          in
            if Vector.sub (isCat, f) then
              let
                val maxCatRef = ref ~1
                val cv = Vector.tabulate (n, fn i =>
                  let val v = RealVector.sub (col, i)
                  in
                    if Real.isNan v then catMissing
                    else
                      let
                        val r = Real.round v
                          handle Overflow =>
                            MlError.fail (MlError.InvalidInput, "categorical value overflows int")
                      in
                        if r < 0 orelse r > maxCatIdLimit orelse Real.abs (v - Real.fromInt r) > 1.0e~6 then
                          MlError.fail (MlError.InvalidInput,
                            "categorical feature " ^ Int.toString f ^
                            " requires non-negative integer categories or NaN")
                        else
                          (if r > !maxCatRef then maxCatRef := r else ();
                           r)
                      end
                  end)
              in
                Array.update (catArr, f, SOME cv);
                Array.update (catMaxArr, f, !maxCatRef)
              end
            else if #isHist vcfg then
              let
                val (cuts, hasFin, maxFin) = buildQuantileCuts (col, n, #maxNumBins vcfg)
                val nCuts = RealVector.length cuts
                val bins = Word8Array.array (n, 0w0)
                fun fillBins i =
                  if i >= n then ()
                  else
                    let val v = RealVector.sub (col, i)
                    in
                      if Real.isNan v then Word8Array.update (bins, i, 0w255)
                      else if nCuts = 0 then Word8Array.update (bins, i, 0w0)
                      else Word8Array.update (bins, i, Word8.fromInt (findBin (cuts, v)));
                      fillBins (i + 1)
                    end
                val () = fillBins 0
              in
                Array.update (histArr, f, SOME {
                  cuts = cuts,
                  nBins = nCuts + 1,
                  hasFinite = hasFin,
                  maxFinite = maxFin,
                  bins = bins
                })
              end
            else ();
            prepFeat (f + 1)
          end
      val () = prepFeat 0
    in
      {
        n = n,
        p = p,
        cols = cols,
        isCat = isCat,
        catCols = Array.vector catArr,
        catMaxIds = Array.vector catMaxArr,
        histFeats = Array.vector histArr
      }
    end

  (* ---- Objective & Gain Math ---- *)

  fun softThresh (g : real, alpha : real) : real =
    if g > alpha then g - alpha
    else if g < ~alpha then g + alpha
    else 0.0

  fun rawLeafWeight (g : real, h : real, regAlpha : real, regLambda : real) : real =
    let val denom = h + regLambda
    in
      if denom <= 0.0 then 0.0
      else ~(softThresh (g, regAlpha)) / denom
    end

  fun leafObjective (g : real, h : real, w : real, regAlpha : real, regLambda : real) : real =
    g * w + 0.5 * (h + regLambda) * w * w + regAlpha * Real.abs w

  type split_cand = {
    feature : int,
    threshold : real,
    catLeft : int list option,
    defaultLeft : bool,
    gain : real,
    gLeft : real,
    hLeft : real,
    cLeft : int,
    gRight : real,
    hRight : real,
    cRight : int,
    vMinL : real,
    vMaxL : real,
    vMinR : real,
    vMaxR : real
  }

  fun evaluateSplit (
    f : int,
    thr : real,
    catLeft : int list option,
    defLeft : bool,
    gL : real, hL : real, cL : int,
    gR : real, hR : real, cR : int,
    parentObj : real,
    vMin : real, vMax : real,
    monoDir : int,
    cfg : config
  ) : split_cand option =
    if cL < #minSamplesLeaf cfg orelse cR < #minSamplesLeaf cfg then NONE
    else if hL < #minChildWeight cfg orelse hR < #minChildWeight cfg then NONE
    else
      let
        val regA = #regAlpha cfg
        val regL = #regLambda cfg
        val wL = clampInterval (rawLeafWeight (gL, hL, regA, regL), vMin, vMax)
        val wR = clampInterval (rawLeafWeight (gR, hR, regA, regL), vMin, vMax)
        val monoOk =
          if monoDir = 1 then wL <= wR
          else if monoDir = ~1 then wL >= wR
          else true
      in
        if not monoOk then NONE
        else
          let
            val childObj =
              leafObjective (gL, hL, wL, regA, regL) +
              leafObjective (gR, hR, wR, regA, regL)
            val rawGain = parentObj - childObj
          in
            if rawGain <= #minSplitGain cfg
               orelse rawGain <= 0.0
               orelse rawGain <= 1.0e~14 * Real.abs parentObj then NONE
            else
              let
                val (vMinL, vMaxL, vMinR, vMaxR) =
                  if monoDir = 1 then
                    let val mid = 0.5 * (wL + wR)
                    in (vMin, mid, mid, vMax) end
                  else if monoDir = ~1 then
                    let val mid = 0.5 * (wL + wR)
                    in (mid, vMax, vMin, mid) end
                  else
                    (vMin, vMax, vMin, vMax)
              in
                SOME {
                  feature = f,
                  threshold = thr,
                  catLeft = catLeft,
                  defaultLeft = defLeft,
                  gain = rawGain,
                  gLeft = gL,
                  hLeft = hL,
                  cLeft = cL,
                  gRight = gR,
                  hRight = hR,
                  cRight = cR,
                  vMinL = vMinL,
                  vMaxL = vMaxL,
                  vMinR = vMinR,
                  vMaxR = vMaxR
                }
              end
          end
      end

  fun pickBetterSplit (bestOpt : split_cand option, candOpt : split_cand option) : split_cand option =
    case (bestOpt, candOpt) of
      (NONE, c) => c
    | (b, NONE) => b
    | (SOME b, SOME c) =>
        if #gain c > #gain b then SOME c else SOME b

  (* ---- Flattened Histograms & Subtraction Trick ---- *)

  type hist_layout = {
    treeNumFeats : int vector,
    featToSlot : int vector,  (* feature index -> index in treeNumFeats, or ~1 *)
    offsets : int vector,
    nBinsVec : int vector,
    totalSlots : int
  }

  type node_hist = {
    gFlat : RealArray.array,
    hFlat : RealArray.array,
    cFlat : int array
  }

  fun makeHistLayout (data : prepared_data, treeFeats : int vector) : hist_layout =
    let
      val p = #p data
      val isCat = #isCat data
      val numRev = ref ([] : int list)
      val () = Vector.app (fn f =>
        if not (Vector.sub (isCat, f)) then numRev := f :: !numRev else ()) treeFeats
      val treeNumFeats = Vector.fromList (List.rev (!numRev))
      val kNum = Vector.length treeNumFeats
      val featToSlotArr = Array.array (p, ~1)
      val offArr = Array.array (kNum, 0)
      val binsArr = Array.array (kNum, 1)
      val histFeats = #histFeats data
      fun lp (k, off) =
        if k >= kNum then off
        else
          let
            val f = Vector.sub (treeNumFeats, k)
            val nb =
              case Vector.sub (histFeats, f) of
                SOME hf => #nBins hf
              | NONE => 1
          in
            Array.update (featToSlotArr, f, k);
            Array.update (offArr, k, off);
            Array.update (binsArr, k, nb);
            lp (k + 1, off + nb + 1)
          end
      val tot = lp (0, 0)
    in
      {
        treeNumFeats = treeNumFeats,
        featToSlot = Array.vector featToSlotArr,
        offsets = Array.vector offArr,
        nBinsVec = Array.vector binsArr,
        totalSlots = tot
      }
    end

  fun buildNodeHist (
    layout : hist_layout,
    data : prepared_data,
    grads : RealVector.vector,
    hess : RealVector.vector,
    samples : int array,
    lo : int,
    hi : int
  ) : node_hist =
    let
      val tot = #totalSlots layout
      val gFlat = RealArray.array (tot, 0.0)
      val hFlat = RealArray.array (tot, 0.0)
      val cFlat = Array.array (tot, 0)
      val kNum = Vector.length (#treeNumFeats layout)
      val tFeats = #treeNumFeats layout
      val offs = #offsets layout
      val nbVec = #nBinsVec layout
      val histFeats = #histFeats data
      val binVecs = Vector.tabulate (kNum, fn k =>
        let val f = Vector.sub (tFeats, k)
        in #bins (Option.valOf (Vector.sub (histFeats, f))) end)
      fun lpSample i =
        if i >= hi then ()
        else
          let
            val row = Array.sub (samples, i)
            val gi = RealVector.sub (grads, row)
            val hiVal = RealVector.sub (hess, row)
            fun lpFeat k =
              if k >= kNum then ()
              else
                let
                  val bins = Vector.sub (binVecs, k)
                  val b = Word8.toInt (Word8Array.sub (bins, row))
                  val nb = Vector.sub (nbVec, k)
                  val slot = Vector.sub (offs, k) + (if b = 255 then nb else b)
                in
                  RealArray.update (gFlat, slot, RealArray.sub (gFlat, slot) + gi);
                  RealArray.update (hFlat, slot, RealArray.sub (hFlat, slot) + hiVal);
                  Array.update (cFlat, slot, Array.sub (cFlat, slot) + 1);
                  lpFeat (k + 1)
                end
          in
            lpFeat 0;
            lpSample (i + 1)
          end
      val () = lpSample lo
    in
      {gFlat = gFlat, hFlat = hFlat, cFlat = cFlat}
    end

  fun subtractNodeHist (layout : hist_layout, parent : node_hist, small : node_hist) : node_hist =
    let
      val tot = #totalSlots layout
      val gFlat = RealArray.array (tot, 0.0)
      val hFlat = RealArray.array (tot, 0.0)
      val cFlat = Array.array (tot, 0)
      val pg = #gFlat parent
      val ph = #hFlat parent
      val pc = #cFlat parent
      val sg = #gFlat small
      val sh = #hFlat small
      val sc = #cFlat small
      fun lp s =
        if s >= tot then ()
        else
          let
            val hDiff = RealArray.sub (ph, s) - RealArray.sub (sh, s)
            val cDiff = Array.sub (pc, s) - Array.sub (sc, s)
          in
            RealArray.update (gFlat, s, RealArray.sub (pg, s) - RealArray.sub (sg, s));
            RealArray.update (hFlat, s, if hDiff < 0.0 then 0.0 else hDiff);
            Array.update (cFlat, s, if cDiff < 0 then 0 else cDiff);
            lp (s + 1)
          end
      val () = lp 0
    in
      {gFlat = gFlat, hFlat = hFlat, cFlat = cFlat}
    end

  (* ---- Split Finding: Hist Numeric, Exact Numeric, Categorical ---- *)

  fun bestHistNumericSplit (
    f : int,
    kSlot : int,
    layout : hist_layout,
    nh : node_hist,
    hf : hist_feature,
    totG : real, totH : real, totC : int,
    parentObj : real,
    vMin : real, vMax : real,
    monoDir : int,
    cfg : config
  ) : split_cand option =
    let
      val off = Vector.sub (#offsets layout, kSlot)
      val nb = Vector.sub (#nBinsVec layout, kSlot)
      val cuts = #cuts hf
      val nCuts = RealVector.length cuts
      val gFlat = #gFlat nh
      val hFlat = #hFlat nh
      val cFlat = #cFlat nh
      val nanSlot = off + nb
      val nanG = RealArray.sub (gFlat, nanSlot)
      val nanH = RealArray.sub (hFlat, nanSlot)
      val nanC = Array.sub (cFlat, nanSlot)
      val finTotG = totG - nanG
      val finTotH = Real.max (0.0, totH - nanH)
      val finTotC = totC - nanC

      fun evalThreshold (thr : real, gLfin : real, hLfin : real, cLfin : int, best0 : split_cand option) =
        let
          val gRfin = finTotG - gLfin
          val hRfin = Real.max (0.0, finTotH - hLfin)
          val cRfin = finTotC - cLfin
        in
          if nanC = 0 then
            let val defL = cLfin >= cRfin
            in
              pickBetterSplit (best0,
                evaluateSplit (f, thr, NONE, defL,
                  gLfin, hLfin, cLfin, gRfin, hRfin, cRfin,
                  parentObj, vMin, vMax, monoDir, cfg))
            end
          else
            let
              val c1 = evaluateSplit (f, thr, NONE, true,
                gLfin + nanG, hLfin + nanH, cLfin + nanC,
                gRfin, hRfin, cRfin,
                parentObj, vMin, vMax, monoDir, cfg)
              val c2 = evaluateSplit (f, thr, NONE, false,
                gLfin, hLfin, cLfin,
                gRfin + nanG, hRfin + nanH, cRfin + nanC,
                parentObj, vMin, vMax, monoDir, cfg)
            in
              pickBetterSplit (pickBetterSplit (best0, c1), c2)
            end
        end

      fun scanBins (b, gAcc, hAcc, cAcc, best) =
        if b >= nCuts then best
        else
          let
            val s = off + b
            val gAcc' = gAcc + RealArray.sub (gFlat, s)
            val hAcc' = hAcc + RealArray.sub (hFlat, s)
            val cAcc' = cAcc + Array.sub (cFlat, s)
            val best' =
              if cAcc' > 0 andalso (finTotC - cAcc') > 0 then
                evalThreshold (RealVector.sub (cuts, b), gAcc', hAcc', cAcc', best)
              else best
          in
            scanBins (b + 1, gAcc', hAcc', cAcc', best')
          end

      val best1 = scanBins (0, 0.0, 0.0, 0, NONE)
      (* Also check splitting all finite values left vs NaN right when NaNs are present *)
      val best2 =
        if nanC > 0 andalso finTotC > 0 andalso #hasFinite hf then
          pickBetterSplit (best1,
            evaluateSplit (f, #maxFinite hf, NONE, false,
              finTotG, finTotH, finTotC, nanG, nanH, nanC,
              parentObj, vMin, vMax, monoDir, cfg))
        else best1
    in
      best2
    end

  fun bestExactNumericSplit (
    f : int,
    col : RealVector.vector,
    grads : RealVector.vector,
    hess : RealVector.vector,
    samples : int array,
    lo : int, hi : int,
    finScratch : int array,
    sortTmp : int array,
    parentObj : real,
    vMin : real, vMax : real,
    monoDir : int,
    cfg : config
  ) : split_cand option =
    let
      fun splitNan (i, nFin, nanG, nanH, nanC, finG, finH) =
        if i >= hi then (nFin, nanG, nanH, nanC, finG, finH)
        else
          let
            val row = Array.sub (samples, i)
            val v = RealVector.sub (col, row)
            val gi = RealVector.sub (grads, row)
            val hiVal = RealVector.sub (hess, row)
          in
            if Real.isNan v then
              splitNan (i + 1, nFin, nanG + gi, nanH + hiVal, nanC + 1, finG, finH)
            else
              (Array.update (finScratch, nFin, row);
               splitNan (i + 1, nFin + 1, nanG, nanH, nanC, finG + gi, finH + hiVal))
          end
      val (nFin, nanG, nanH, nanC, finTotG, finTotH) = splitNan (lo, 0, 0.0, 0.0, 0, 0.0, 0.0)
    in
      if nFin = 0 then NONE
      else
        let
          val () = sortIntSlice (fn (a, b) =>
            Real.compare (RealVector.sub (col, a), RealVector.sub (col, b))) (finScratch, 0, nFin - 1) sortTmp
          val maxFinVal = RealVector.sub (col, Array.sub (finScratch, nFin - 1))

          fun evalThreshold (thr, gLfin, hLfin, cLfin, best0) =
            let
              val gRfin = finTotG - gLfin
              val hRfin = Real.max (0.0, finTotH - hLfin)
              val cRfin = nFin - cLfin
            in
              if nanC = 0 then
                let val defL = cLfin >= cRfin
                in
                  pickBetterSplit (best0,
                    evaluateSplit (f, thr, NONE, defL,
                      gLfin, hLfin, cLfin, gRfin, hRfin, cRfin,
                      parentObj, vMin, vMax, monoDir, cfg))
                end
              else
                let
                  val c1 = evaluateSplit (f, thr, NONE, true,
                    gLfin + nanG, hLfin + nanH, cLfin + nanC,
                    gRfin, hRfin, cRfin,
                    parentObj, vMin, vMax, monoDir, cfg)
                  val c2 = evaluateSplit (f, thr, NONE, false,
                    gLfin, hLfin, cLfin,
                    gRfin + nanG, hRfin + nanH, cRfin + nanC,
                    parentObj, vMin, vMax, monoDir, cfg)
                in
                  pickBetterSplit (pickBetterSplit (best0, c1), c2)
                end
            end

          fun scan (idx, gAcc, hAcc, cAcc, best) =
            if idx >= nFin - 1 then best
            else
              let
                val row = Array.sub (finScratch, idx)
                val nextRow = Array.sub (finScratch, idx + 1)
                val gAcc' = gAcc + RealVector.sub (grads, row)
                val hAcc' = hAcc + RealVector.sub (hess, row)
                val cAcc' = cAcc + 1
                val va = RealVector.sub (col, row)
                val vb = RealVector.sub (col, nextRow)
                val best' =
                  if va < vb then
                    evalThreshold (safeMidpoint (va, vb), gAcc', hAcc', cAcc', best)
                  else best
              in
                scan (idx + 1, gAcc', hAcc', cAcc', best')
              end

          val best1 = scan (0, 0.0, 0.0, 0, NONE)
          val best2 =
            if nanC > 0 then
              pickBetterSplit (best1,
                evaluateSplit (f, maxFinVal, NONE, false,
                  finTotG, finTotH, nFin, nanG, nanH, nanC,
                  parentObj, vMin, vMax, monoDir, cfg))
            else best1
        in
          best2
        end
    end

  fun bestCategoricalSplit (
    f : int,
    catCol : int vector,
    maxCatId : int,
    grads : RealVector.vector,
    hess : RealVector.vector,
    samples : int array,
    lo : int, hi : int,
    finScratch : int array,
    sortTmp : int array,
    parentObj : real,
    vMin : real, vMax : real,
    cfg : config
  ) : split_cand option =
    let
      val m = hi - lo
    in
      if m < 2 then NONE
      else
        let
          (* Collect observed (catId, g, h, cnt) and NaN stats *)
          val nanG = ref 0.0
          val nanH = ref 0.0
          val nanC = ref 0
          val finTotG = ref 0.0
          val finTotH = ref 0.0
          val finTotC = ref 0
          val groups : (int * real * real * int) list =
            if maxCatId >= 0 andalso maxCatId < 4096 then
              let
                val sz = maxCatId + 1
                val gArr = RealArray.array (sz, 0.0)
                val hArr = RealArray.array (sz, 0.0)
                val cArr = Array.array (sz, 0)
                val seenRev = ref ([] : int list)
                fun lp i =
                  if i >= hi then ()
                  else
                    let
                      val row = Array.sub (samples, i)
                      val cid = Vector.sub (catCol, row)
                      val gi = RealVector.sub (grads, row)
                      val hiVal = RealVector.sub (hess, row)
                    in
                      if cid = catMissing then
                        (nanG := !nanG + gi; nanH := !nanH + hiVal; nanC := !nanC + 1)
                      else
                        (finTotG := !finTotG + gi; finTotH := !finTotH + hiVal; finTotC := !finTotC + 1;
                         if Array.sub (cArr, cid) = 0 then seenRev := cid :: !seenRev else ();
                         RealArray.update (gArr, cid, RealArray.sub (gArr, cid) + gi);
                         RealArray.update (hArr, cid, RealArray.sub (hArr, cid) + hiVal);
                         Array.update (cArr, cid, Array.sub (cArr, cid) + 1));
                      lp (i + 1)
                    end
                val () = lp lo
              in
                List.map (fn cid =>
                  (cid, RealArray.sub (gArr, cid), RealArray.sub (hArr, cid), Array.sub (cArr, cid)))
                  (!seenRev)
              end
            else
              let
                fun splitNan (i, nFin) =
                  if i >= hi then nFin
                  else
                    let
                      val row = Array.sub (samples, i)
                      val cid = Vector.sub (catCol, row)
                      val gi = RealVector.sub (grads, row)
                      val hiVal = RealVector.sub (hess, row)
                    in
                      if cid = catMissing then
                        (nanG := !nanG + gi; nanH := !nanH + hiVal; nanC := !nanC + 1;
                         splitNan (i + 1, nFin))
                      else
                        (finTotG := !finTotG + gi; finTotH := !finTotH + hiVal; finTotC := !finTotC + 1;
                         Array.update (finScratch, nFin, row);
                         splitNan (i + 1, nFin + 1))
                    end
                val nFin = splitNan (lo, 0)
              in
                if nFin = 0 then []
                else
                  let
                    val () = sortIntSlice (fn (a, b) =>
                      Int.compare (Vector.sub (catCol, a), Vector.sub (catCol, b))) (finScratch, 0, nFin - 1) sortTmp
                    fun collect (idx, curC, gAcc, hAcc, cAcc, accRev) =
                      if idx >= nFin then (curC, gAcc, hAcc, cAcc) :: accRev
                      else
                        let
                          val row = Array.sub (finScratch, idx)
                          val cid = Vector.sub (catCol, row)
                          val gi = RealVector.sub (grads, row)
                          val hiVal = RealVector.sub (hess, row)
                        in
                          if cid = curC then
                            collect (idx + 1, curC, gAcc + gi, hAcc + hiVal, cAcc + 1, accRev)
                          else
                            collect (idx + 1, cid, gi, hiVal, 1, (curC, gAcc, hAcc, cAcc) :: accRev)
                        end
                    val r0 = Array.sub (finScratch, 0)
                  in
                    collect (1, Vector.sub (catCol, r0), RealVector.sub (grads, r0),
                             RealVector.sub (hess, r0), 1, [])
                  end
              end
          val kCats = List.length groups
        in
          if kCats = 0 then NONE
          else if kCats = 1 then
            if !nanC > 0 then
              let val (c0, g0, h0, cnt0) = List.hd groups
              in
                evaluateSplit (f, 0.0, SOME [c0], false,
                  g0, h0, cnt0, !nanG, !nanH, !nanC,
                  parentObj, vMin, vMax, 0, cfg)
              end
            else NONE
          else
            let
              val catVec = Vector.fromList groups
              val ordArr = Array.tabulate (kCats, fn i => i)
              fun ratioScore idx =
                let
                  val (_, g, h, _) = Vector.sub (catVec, idx)
                  val denom = h + #regLambda cfg
                in
                  if denom <= 0.0 then 0.0 else g / denom
                end
              val () = ArraySort.sort (fn (a, b) =>
                let
                  val ra = ratioScore a
                  val rb = ratioScore b
                in
                  case Real.compare (ra, rb) of
                    EQUAL =>
                      let
                        val (ca, _, _, _) = Vector.sub (catVec, a)
                        val (cb, _, _, _) = Vector.sub (catVec, b)
                      in Int.compare (ca, cb) end
                  | ord => ord
                end) ordArr
              val ng = !nanG
              val nh = !nanH
              val nc = !nanC
              val fg = !finTotG
              val fh = !finTotH
              val fc = !finTotC

              fun scan (pos, gAcc, hAcc, cAcc, bestGain, bestPos, bestDefL) =
                if pos >= kCats - 1 then
                  if nc > 0 then
                    (case evaluateSplit (f, 0.0, SOME [], false,
                            fg, fh, fc, ng, nh, nc,
                            parentObj, vMin, vMax, 0, cfg) of
                       NONE => (bestGain, bestPos, bestDefL)
                     | SOME cand =>
                         if #gain cand > bestGain then (#gain cand, kCats - 1, false)
                         else (bestGain, bestPos, bestDefL))
                  else (bestGain, bestPos, bestDefL)
                else
                  let
                    val (_, gi, hiVal, ci) = Vector.sub (catVec, Array.sub (ordArr, pos))
                    val gAcc' = gAcc + gi
                    val hAcc' = hAcc + hiVal
                    val cAcc' = cAcc + ci
                    val gR = fg - gAcc'
                    val hR = Real.max (0.0, fh - hAcc')
                    val cR = fc - cAcc'
                    fun trySide (defL, bg, bp, bd) =
                      let
                        val (gl, hl, cl, gr, hr, cr) =
                          if nc = 0 then (gAcc', hAcc', cAcc', gR, hR, cR)
                          else if defL then (gAcc' + ng, hAcc' + nh, cAcc' + nc, gR, hR, cR)
                          else (gAcc', hAcc', cAcc', gR + ng, hR + nh, cR + nc)
                      in
                        case evaluateSplit (f, 0.0, SOME [], defL,
                               gl, hl, cl, gr, hr, cr,
                               parentObj, vMin, vMax, 0, cfg) of
                          NONE => (bg, bp, bd)
                        | SOME cand =>
                            if #gain cand > bg then (#gain cand, pos, defL)
                            else (bg, bp, bd)
                      end
                    val (bg1, bp1, bd1) =
                      if nc = 0 then trySide (cAcc' >= cR, bestGain, bestPos, bestDefL)
                      else
                        let val s1 = trySide (true, bestGain, bestPos, bestDefL)
                        in trySide (false, #1 s1, #2 s1, #3 s1) end
                  in
                    scan (pos + 1, gAcc', hAcc', cAcc', bg1, bp1, bd1)
                  end

              val (bestG, bestPos, bestDefL) = scan (0, 0.0, 0.0, 0, ~1.0, ~1, false)
            in
              if bestPos < 0 then NONE
              else
                let
                  val leftList = List.tabulate (bestPos + 1, fn i =>
                    #1 (Vector.sub (catVec, Array.sub (ordArr, i))))
                  val sortedLeft = ListSort.sort Int.compare leftList
                  val gAcc = ref 0.0
                  val hAcc = ref 0.0
                  val cAcc = ref 0
                  fun sumPrefix i =
                    if i > bestPos then ()
                    else
                      let val (_, gi, hiVal, ci) = Vector.sub (catVec, Array.sub (ordArr, i))
                      in
                        gAcc := !gAcc + gi; hAcc := !hAcc + hiVal; cAcc := !cAcc + ci;
                        sumPrefix (i + 1)
                      end
                  val () = sumPrefix 0
                  val gLfin = !gAcc
                  val hLfin = !hAcc
                  val cLfin = !cAcc
                  val gRfin = fg - gLfin
                  val hRfin = Real.max (0.0, fh - hLfin)
                  val cRfin = fc - cLfin
                  val (gl, hl, cl, gr, hr, cr) =
                    if nc = 0 then (gLfin, hLfin, cLfin, gRfin, hRfin, cRfin)
                    else if bestDefL then (gLfin + ng, hLfin + nh, cLfin + nc, gRfin, hRfin, cRfin)
                    else (gLfin, hLfin, cLfin, gRfin + ng, hRfin + nh, cRfin + nc)
                in
                  evaluateSplit (f, 0.0, SOME sortedLeft, bestDefL,
                    gl, hl, cl, gr, hr, cr,
                    parentObj, vMin, vMax, 0, cfg)
                end
            end
        end
    end

  fun isFeatureAllowed (f : int, allowedGroups : bool vector option, vcfg : validated_cfg) : bool =
    case (allowedGroups, #interMasks vcfg) of
      (SOME ag, SOME masks) =>
        let
          val fm = Vector.sub (masks, f)
          val ng = #nInterGroups vcfg
          fun lp i =
            if i >= ng then false
            else if Vector.sub (ag, i) andalso Vector.sub (fm, i) then true
            else lp (i + 1)
        in
          lp 0
        end
    | _ => true

  fun nextAllowedGroups (f : int, allowedGroups : bool vector option, vcfg : validated_cfg) : bool vector option =
    case (allowedGroups, #interMasks vcfg) of
      (SOME ag, SOME masks) =>
        let
          val fm = Vector.sub (masks, f)
          val ng = #nInterGroups vcfg
        in
          SOME (Vector.tabulate (ng, fn i => Vector.sub (ag, i) andalso Vector.sub (fm, i)))
        end
    | _ => allowedGroups

  fun findBestNodeSplit (
    data : prepared_data,
    vcfg : validated_cfg,
    cfg : config,
    layout : hist_layout,
    nodeHistOpt : node_hist option,
    grads : RealVector.vector,
    hess : RealVector.vector,
    samples : int array,
    lo : int, hi : int,
    finScratch : int array,
    sortTmp : int array,
    totG : real, totH : real,
    vMin : real, vMax : real,
    candFeats : int vector,
    allowedGroups : bool vector option
  ) : split_cand option =
    let
      val totC = hi - lo
    in
      if totC < 2 * #minSamplesLeaf cfg orelse totH < 2.0 * #minChildWeight cfg then NONE
      else
        let
          val regA = #regAlpha cfg
          val regL = #regLambda cfg
          val wParent = clampInterval (rawLeafWeight (totG, totH, regA, regL), vMin, vMax)
          val parentObj = leafObjective (totG, totH, wParent, regA, regL)
          val nCand = Vector.length candFeats
          val isCat = #isCat data
          val catCols = #catCols data
          val catMaxIds = #catMaxIds data
          val cols = #cols data
          val histFeats = #histFeats data
          val featToSlot = #featToSlot layout
          val monoOpt = #mono vcfg

          fun lp (idx, best) =
            if idx >= nCand then best
            else
              let
                val f = Vector.sub (candFeats, idx)
              in
                if not (isFeatureAllowed (f, allowedGroups, vcfg)) then lp (idx + 1, best)
                else if Vector.sub (isCat, f) then
                  let
                    val catCol = Option.valOf (Vector.sub (catCols, f))
                    val maxCid = Vector.sub (catMaxIds, f)
                    val cand = bestCategoricalSplit (
                      f, catCol, maxCid, grads, hess, samples, lo, hi,
                      finScratch, sortTmp, parentObj, vMin, vMax, cfg)
                  in
                    lp (idx + 1, pickBetterSplit (best, cand))
                  end
                else
                  let
                    val monoDir =
                      case monoOpt of
                        NONE => 0
                      | SOME mv => Vector.sub (mv, f)
                    val cand =
                      case (#isHist vcfg, nodeHistOpt) of
                        (true, SOME nh) =>
                          let
                            val kSlot = Vector.sub (featToSlot, f)
                            val hf = Option.valOf (Vector.sub (histFeats, f))
                          in
                            bestHistNumericSplit (
                              f, kSlot, layout, nh, hf, totG, totH, totC,
                              parentObj, vMin, vMax, monoDir, cfg)
                          end
                      | _ =>
                          bestExactNumericSplit (
                            f, Vector.sub (cols, f), grads, hess, samples, lo, hi,
                            finScratch, sortTmp, parentObj, vMin, vMax, monoDir, cfg)
                  in
                    lp (idx + 1, pickBetterSplit (best, cand))
                  end
              end
        in
          lp (0, NONE)
        end
    end

  fun partitionSamples (
    data : prepared_data,
    samples : int array,
    lo : int, hi : int,
    sp : split_cand
  ) : int =
    let
      val f = #feature sp
      val defL = #defaultLeft sp
      val goesLeft : int -> bool =
        case #catLeft sp of
          SOME cats =>
            let
              val catCol = Option.valOf (Vector.sub (#catCols data, f))
              val catVec = Vector.fromList cats
            in
              fn row =>
                let val cid = Vector.sub (catCol, row)
                in
                  if cid = catMissing then defL
                  else bsearchInt (catVec, cid)
                end
            end
        | NONE =>
            let
              val col = Vector.sub (#cols data, f)
              val thr = #threshold sp
            in
              fn row =>
                let val v = RealVector.sub (col, row)
                in
                  if Real.isNan v then defL
                  else v <= thr
                end
            end
      fun loop (i, j) =
        if i > j then i
        else if goesLeft (Array.sub (samples, i)) then loop (i + 1, j)
        else
          let
            val tmp = Array.sub (samples, i)
          in
            Array.update (samples, i, Array.sub (samples, j));
            Array.update (samples, j, tmp);
            loop (i, j - 1)
          end
    in
      loop (lo, hi - 1)
    end

  (* ---- Tree Builders (DepthWise & LeafWise) ---- *)

  datatype leaf_refine =
      RefineNewton
    | RefineQuantile of real * RealVector.vector * RealVector.vector  (* alpha, residuals, sampleWeights *)

  fun computeLeafValue (
    refine : leaf_refine,
    g : real, h : real,
    vMin : real, vMax : real,
    samples : int array, lo : int, hi : int,
    cfg : config
  ) : real =
    case refine of
      RefineNewton =>
        clampInterval (rawLeafWeight (g, h, #regAlpha cfg, #regLambda cfg), vMin, vMax)
    | RefineQuantile (alpha, resVec, wVec) =>
        let
          val q = weightedQuantile (alpha, resVec, wVec, samples, lo, hi)
          val shrunk =
            if #regLambda cfg > 0.0 andalso h > 0.0 then
              q * (h / (h + #regLambda cfg))
            else q
        in
          clampInterval (shrunk, vMin, vMax)
        end

  fun sumStats (grads : RealVector.vector, hess : RealVector.vector,
                samples : int array, lo : int, hi : int) : real * real =
    let
      fun lp (i, gAcc, hAcc) =
        if i >= hi then (gAcc, hAcc)
        else
          let val row = Array.sub (samples, i)
          in lp (i + 1, gAcc + RealVector.sub (grads, row), hAcc + RealVector.sub (hess, row)) end
    in
      lp (lo, 0.0, 0.0)
    end

  fun buildTree (
    data : prepared_data,
    vcfg : validated_cfg,
    cfg : config,
    grads : RealVector.vector,
    hess : RealVector.vector,
    refine : leaf_refine,
    trainIndices : int vector,
    g0 : Random.gen
  ) : gbdt_tree * Random.gen =
    let
      val n = #n data
      val p = #p data
      val nSub =
        if #subsample cfg < 1.0 then
          Int.max (1, Real.round (#subsample cfg * Real.fromInt (Vector.length trainIndices)))
        else Vector.length trainIndices
      val (subIdx, g1) = sampleSubsetFromVec (trainIndices, nSub, g0)
      val mSub = Vector.length subIdx
      val samples = Array.tabulate (mSub, fn i => Vector.sub (subIdx, i))
      val finScratch = Array.array (mSub, 0)
      val sortTmp = Array.array (mSub, 0)

      val allFeats = Vector.tabulate (p, fn i => i)
      val kTree =
        if #colsampleByTree cfg < 1.0 then
          Int.max (1, Real.round (#colsampleByTree cfg * Real.fromInt p))
        else p
      val (treeFeats, g2) = sampleSubsetFromVec (allFeats, kTree, g1)

      val maxD = #maxDepth cfg
      val (levelFeatsVec, gOut) =
        if maxD <= 0 then (Vector.fromList [], g2)
        else if #colsampleByLevel cfg >= 1.0 then
          (Vector.tabulate (maxD, fn _ => treeFeats), g2)
        else
          let
            val kLvl = Int.max (1, Real.round (#colsampleByLevel cfg * Real.fromInt kTree))
            fun lp (d, g, accRev) =
              if d >= maxD then (Vector.fromList (List.rev accRev), g)
              else
                let val (lf, g') = sampleSubsetFromVec (treeFeats, kLvl, g)
                in lp (d + 1, g', lf :: accRev) end
          in
            lp (0, g2, [])
          end

      val layout = makeHistLayout (data, treeFeats)
      val initAllowed : bool vector option =
        case #interMasks vcfg of
          NONE => NONE
        | SOME _ => SOME (Vector.tabulate (#nInterGroups vcfg, fn _ => true))

      val (rootG, rootH) = sumStats (grads, hess, samples, 0, mSub)
      val negInf = Real.negInf
      val posInf = Real.posInf

      val emptyNode : tree_node = {
        feature = leafFeature,
        threshold = 0.0,
        catLeft = NONE,
        defaultLeft = false,
        leftChild = leafChild,
        rightChild = leafChild,
        gain = 0.0,
        cover = 0.0,
        value = 0.0
      }

      val nodeCap = ref 64
      val nodeCount = ref 0
      val nodeArr = ref (Array.array (64, emptyNode))

      fun allocNode () : int =
        let
          val id = !nodeCount
          val cap = !nodeCap
          val () =
            if id >= cap then
              let
                val newCap = cap * 2
                val oldA = !nodeArr
                val newA = Array.array (newCap, emptyNode)
                fun cp i = if i >= cap then () else (Array.update (newA, i, Array.sub (oldA, i)); cp (i + 1))
              in
                cp 0;
                nodeArr := newA;
                nodeCap := newCap
              end
            else ()
        in
          nodeCount := id + 1;
          id
        end

      fun setLeaf (id : int, g : real, h : real, vMin : real, vMax : real, lo : int, hi : int) : unit =
        let
          val v = computeLeafValue (refine, g, h, vMin, vMax, samples, lo, hi, cfg)
        in
          Array.update (!nodeArr, id, {
            feature = leafFeature,
            threshold = 0.0,
            catLeft = NONE,
            defaultLeft = false,
            leftChild = leafChild,
            rightChild = leafChild,
            gain = 0.0,
            cover = h,
            value = v
          })
        end

      fun setInternal (id : int, sp : split_cand, lc : int, rc : int, h : real) : unit =
        Array.update (!nodeArr, id, {
          feature = #feature sp,
          threshold = #threshold sp,
          catLeft = #catLeft sp,
          defaultLeft = #defaultLeft sp,
          leftChild = lc,
          rightChild = rc,
          gain = #gain sp,
          cover = h,
          value = 0.0
        })

      val maxNodesLim = #maxNodes MlError.defaultLimits

      fun isEligible (depth : int, lo : int, hi : int, h : real) : bool =
        depth < maxD
        andalso !nodeCount + 2 <= maxNodesLim
        andalso (hi - lo) >= 2 * #minSamplesLeaf cfg
        andalso h >= 2.0 * #minChildWeight cfg

      fun refineChildBounds (sp : split_cand, lo : int, mid : int, hi : int, vMin : real, vMax : real)
          : real * real * real * real =
        case (refine, #mono vcfg) of
          (RefineQuantile _, SOME mv) =>
            let
              val monoDir = Vector.sub (mv, #feature sp)
            in
              if monoDir = 0 then (#vMinL sp, #vMaxL sp, #vMinR sp, #vMaxR sp)
              else
                let
                  val qL = computeLeafValue (refine, #gLeft sp, #hLeft sp, vMin, vMax, samples, lo, mid, cfg)
                  val qR = computeLeafValue (refine, #gRight sp, #hRight sp, vMin, vMax, samples, mid, hi, cfg)
                  val midVal = 0.5 * qL + 0.5 * qR
                in
                  if monoDir = 1 then (vMin, midVal, midVal, vMax)
                  else (midVal, vMax, vMin, midVal)
                end
            end
        | _ => (#vMinL sp, #vMaxL sp, #vMinR sp, #vMaxR sp)

      fun makeChildHists (parentHistOpt : node_hist option, lo : int, mid : int, hi : int,
                          depthChild : int, hL : real, hR : real) : node_hist option * node_hist option =
        if not (#isHist vcfg) orelse #totalSlots layout = 0 then (NONE, NONE)
        else if depthChild >= maxD then (NONE, NONE)
        else
          let
            val eligL = isEligible (depthChild, lo, mid, hL)
            val eligR = isEligible (depthChild, mid, hi, hR)
          in
            if not eligL andalso not eligR then (NONE, NONE)
            else
              case parentHistOpt of
                NONE => (NONE, NONE)
              | SOME pHist =>
                  let
                    val nL = mid - lo
                    val nR = hi - mid
                  in
                    if nL <= nR then
                      if not eligR then
                        (SOME (buildNodeHist (layout, data, grads, hess, samples, lo, mid)), NONE)
                      else
                        let
                          val hSmall = buildNodeHist (layout, data, grads, hess, samples, lo, mid)
                          val hLarge = subtractNodeHist (layout, pHist, hSmall)
                        in
                          (if eligL then SOME hSmall else NONE, SOME hLarge)
                        end
                    else
                      if not eligL then
                        (NONE, SOME (buildNodeHist (layout, data, grads, hess, samples, mid, hi)))
                      else
                        let
                          val hSmall = buildNodeHist (layout, data, grads, hess, samples, mid, hi)
                          val hLarge = subtractNodeHist (layout, pHist, hSmall)
                        in
                          (SOME hLarge, if eligR then SOME hSmall else NONE)
                        end
                  end
          end

      val rootId = allocNode ()
      val rootHistOpt =
        if #isHist vcfg andalso #totalSlots layout > 0 andalso isEligible (0, 0, mSub, rootH) then
          SOME (buildNodeHist (layout, data, grads, hess, samples, 0, mSub))
        else NONE

      val () =
        if maxD <= 0 then
          setLeaf (rootId, rootG, rootH, negInf, posInf, 0, mSub)
        else if not (#isLeafWise vcfg) then
          (* Depth-Wise (XGBoost) BFS *)
          let
            fun expandLevel (depth : int, queue : (int * int * int * real * real * real * real * bool vector option * node_hist option) list) =
              case queue of
                [] => ()
              | _ =>
                  if depth >= maxD then
                    List.app (fn (nid, lo, hi, g, h, vMin, vMax, _, _) =>
                      setLeaf (nid, g, h, vMin, vMax, lo, hi)) queue
                  else
                    let
                      val candFeats = Vector.sub (levelFeatsVec, depth)
                      fun procNode ((nid, lo, hi, g, h, vMin, vMax, allowed, nhOpt), nextRev) =
                        let
                          val spOpt =
                            if isEligible (depth, lo, hi, h) then
                              findBestNodeSplit (
                                data, vcfg, cfg, layout, nhOpt, grads, hess,
                                samples, lo, hi, finScratch, sortTmp,
                                g, h, vMin, vMax, candFeats, allowed)
                            else NONE
                        in
                          case spOpt of
                            NONE =>
                              (setLeaf (nid, g, h, vMin, vMax, lo, hi); nextRev)
                          | SOME sp =>
                              let
                                val mid = partitionSamples (data, samples, lo, hi, sp)
                                val (vMinL, vMaxL, vMinR, vMaxR) =
                                  refineChildBounds (sp, lo, mid, hi, vMin, vMax)
                                val lc = allocNode ()
                                val rc = allocNode ()
                                val () = setInternal (nid, sp, lc, rc, h)
                                val nextAllowed = nextAllowedGroups (#feature sp, allowed, vcfg)
                                val (hlOpt, hrOpt) =
                                  makeChildHists (nhOpt, lo, mid, hi, depth + 1, #hLeft sp, #hRight sp)
                                val leftItem = (lc, lo, mid, #gLeft sp, #hLeft sp, vMinL, vMaxL, nextAllowed, hlOpt)
                                val rightItem = (rc, mid, hi, #gRight sp, #hRight sp, vMinR, vMaxR, nextAllowed, hrOpt)
                              in
                                rightItem :: leftItem :: nextRev
                              end
                        end
                      val nextLevel = List.rev (List.foldl procNode [] queue)
                    in
                      expandLevel (depth + 1, nextLevel)
                    end
          in
            expandLevel (0, [(rootId, 0, mSub, rootG, rootH, negInf, posInf, initAllowed, rootHistOpt)])
          end
        else
          (* Leaf-Wise (LightGBM) Priority Queue *)
          let
            val maxLeaves = #maxLeaves vcfg
            type pq_item = {
              nid : int,
              depth : int,
              lo : int,
              hi : int,
              g : real,
              h : real,
              vMin : real,
              vMax : real,
              allowed : bool vector option,
              nhOpt : node_hist option,
              sp : split_cand
            }
            fun cmpPq (a : pq_item, b : pq_item) : order =
              case Real.compare (#gain (#sp b), #gain (#sp a)) of
                EQUAL => Int.compare (#nid a, #nid b)
              | ord => ord
            val pq : pq_item PriorityQueue.t = PriorityQueue.new cmpPq

            fun considerLeaf (nid, depth, lo, hi, g, h, vMin, vMax, allowed, nhOpt) =
              let
                val spOpt =
                  if isEligible (depth, lo, hi, h) then
                    findBestNodeSplit (
                      data, vcfg, cfg, layout, nhOpt, grads, hess,
                      samples, lo, hi, finScratch, sortTmp,
                      g, h, vMin, vMax, Vector.sub (levelFeatsVec, depth), allowed)
                  else NONE
              in
                case spOpt of
                  NONE => setLeaf (nid, g, h, vMin, vMax, lo, hi)
                | SOME sp =>
                    PriorityQueue.push (pq, {
                      nid = nid, depth = depth, lo = lo, hi = hi,
                      g = g, h = h, vMin = vMin, vMax = vMax,
                      allowed = allowed, nhOpt = nhOpt, sp = sp
                    })
              end

            val () = considerLeaf (rootId, 0, 0, mSub, rootG, rootH, negInf, posInf, initAllowed, rootHistOpt)
            val nLeaves = ref 1

            fun loopPq () =
              if !nLeaves >= maxLeaves orelse !nodeCount + 2 > maxNodesLim then ()
              else
                case PriorityQueue.pop pq of
                  NONE => ()
                | SOME item =>
                    let
                      val sp = #sp item
                      val lo = #lo item
                      val hi = #hi item
                      val mid = partitionSamples (data, samples, lo, hi, sp)
                      val (vMinL, vMaxL, vMinR, vMaxR) =
                        refineChildBounds (sp, lo, mid, hi, #vMin item, #vMax item)
                      val lc = allocNode ()
                      val rc = allocNode ()
                      val () = setInternal (#nid item, sp, lc, rc, #h item)
                      val () = nLeaves := !nLeaves + 1
                      val nextDepth = #depth item + 1
                      val nextAllowed = nextAllowedGroups (#feature sp, #allowed item, vcfg)
                      val (hlOpt, hrOpt) =
                        if !nLeaves >= maxLeaves orelse !nodeCount + 2 > maxNodesLim then (NONE, NONE)
                        else makeChildHists (#nhOpt item, lo, mid, hi, nextDepth, #hLeft sp, #hRight sp)
                    in
                      if !nLeaves >= maxLeaves orelse !nodeCount + 2 > maxNodesLim then
                        (setLeaf (lc, #gLeft sp, #hLeft sp, vMinL, vMaxL, lo, mid);
                         setLeaf (rc, #gRight sp, #hRight sp, vMinR, vMaxR, mid, hi))
                      else
                        (considerLeaf (lc, nextDepth, lo, mid, #gLeft sp, #hLeft sp, vMinL, vMaxL, nextAllowed, hlOpt);
                         considerLeaf (rc, nextDepth, mid, hi, #gRight sp, #hRight sp, vMinR, vMaxR, nextAllowed, hrOpt);
                         loopPq ())
                    end

            val () = loopPq ()
            fun drainRemaining () =
              case PriorityQueue.pop pq of
                NONE => ()
              | SOME item =>
                  (setLeaf (#nid item, #g item, #h item, #vMin item, #vMax item, #lo item, #hi item);
                   drainRemaining ())
            val () = drainRemaining ()
          in
            ()
          end

      val finalNodes = Vector.tabulate (!nodeCount, fn i => Array.sub (!nodeArr, i))
    in
      ({nodes = finalNodes}, gOut)
    end

  (* ---- Tree Traversal & Validation ---- *)

  fun traverseTree (nodes : tree_node vector, xv : RealVector.vector, rowOff : int) : real =
    let
      fun go u =
        let
          val nd = Vector.sub (nodes, u)
          val f = #feature nd
        in
          if f = leafFeature then #value nd
          else
            let
              val v = RealVector.sub (xv, rowOff + f)
              val goLeft =
                if Real.isNan v then #defaultLeft nd
                else
                  case #catLeft nd of
                    NONE => v <= #threshold nd
                  | SOME cats =>
                      let
                        fun matchCat xs =
                          case xs of
                            [] => false
                          | c :: cs => Real.abs (v - Real.fromInt c) <= 1.0e~6 orelse matchCat cs
                      in
                        matchCat cats
                      end
            in
              go (if goLeft then #leftChild nd else #rightChild nd)
            end
        end
    in
      go 0
    end

  fun validateGbdtTree (nFeatures : int, t : gbdt_tree) : unit =
    let
      val lim = MlError.defaultLimits
      val nodes = #nodes t
      val nNodes = Vector.length nodes
      val () =
        if nNodes < 1 then
          MlError.fail (MlError.InvalidInput, "gbdt_tree must have at least 1 node")
        else if nNodes > #maxNodes lim then
          MlError.fail (MlError.LimitExceeded, "gbdt_tree node count exceeds maxNodes")
        else ()
      fun chkNode u =
        if u >= nNodes then ()
        else
          let
            val nd = Vector.sub (nodes, u)
            val f = #feature nd
            val thr = #threshold nd
            val lc = #leftChild nd
            val rc = #rightChild nd
            val g = #gain nd
            val cov = #cover nd
            val v = #value nd
          in
            if not (Real.isFinite thr) orelse not (Real.isFinite g)
               orelse not (Real.isFinite cov) orelse not (Real.isFinite v) then
              MlError.fail (MlError.NonFiniteInput, "gbdt_tree node contains non-finite scalar")
            else if cov < 0.0 orelse g < 0.0 then
              MlError.fail (MlError.InvalidInput, "gbdt_tree node contains negative cover or gain")
            else if f = leafFeature then
              if lc <> leafChild orelse rc <> leafChild orelse Option.isSome (#catLeft nd) then
                MlError.fail (MlError.InvalidInput, "gbdt_tree leaf node has invalid child or catLeft")
              else chkNode (u + 1)
            else
              if f < 0 orelse f >= nFeatures then
                MlError.fail (MlError.InvalidInput, "gbdt_tree feature index out of bounds")
              else if lc < 0 orelse lc >= nNodes orelse rc < 0 orelse rc >= nNodes orelse lc = rc then
                MlError.fail (MlError.InvalidInput, "gbdt_tree child index invalid or self-loop")
              else
                let
                  val () =
                    case #catLeft nd of
                      NONE => ()
                    | SOME [] =>
                        MlError.fail (MlError.InvalidInput, "gbdt_tree catLeft must be non-empty when SOME")
                    | SOME cats =>
                        List.app (fn c =>
                          if c < 0 orelse c > maxCatIdLimit then
                            MlError.fail (MlError.InvalidInput, "gbdt_tree catLeft contains invalid category")
                          else ()) cats
                in
                  chkNode (u + 1)
                end
          end
      val () = chkNode 0
      val color = Array.array (nNodes, 0)
      fun dfs (u : int, depth : int) : unit =
        if depth > #maxTreeDepth lim then
          MlError.fail (MlError.LimitExceeded, "gbdt_tree depth exceeds maxTreeDepth")
        else
          let
            val c = Array.sub (color, u)
          in
            if c <> 0 then
              MlError.fail (MlError.InvalidInput, "gbdt_tree contains cycle or shared DAG node")
            else
              let val nd = Vector.sub (nodes, u)
              in
                Array.update (color, u, 1);
                if #feature nd <> leafFeature then
                  (dfs (#leftChild nd, depth + 1);
                   dfs (#rightChild nd, depth + 1))
                else ();
                Array.update (color, u, 2)
              end
          end
      val () = dfs (0, 0)
      fun chkReach u =
        if u >= nNodes then ()
        else if Array.sub (color, u) <> 2 then
          MlError.fail (MlError.InvalidInput, "gbdt_tree contains unreachable node")
        else chkReach (u + 1)
    in
      chkReach 0
    end

  fun validateClassesTensor (classes : Tensor.i64) : int =
    let
      val lim = MlError.defaultLimits
      val k =
        case Tensor.shape classes of
          [m] =>
            if m < 2 then
              MlError.fail (MlError.InvalidLabel, "classifier requires at least 2 classes")
            else if m > #maxClasses lim then
              MlError.fail (MlError.LimitExceeded, "classes exceeds maxClasses")
            else m
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "classes must be 1-D, got rank " ^ Int.toString (List.length s))
      val cv = Tensor.toVector classes
      fun chkAsc i =
        if i >= k then ()
        else if Int64.< (Vector.sub (cv, i - 1), Vector.sub (cv, i)) then chkAsc (i + 1)
        else MlError.fail (MlError.InvalidInput, "classes must be strictly ascending and unique")
      val () = chkAsc 1
    in
      k
    end

  fun computeImportances (kind : string, nFeatures : int, trees : gbdt_tree vector) : Tensor.f64 =
    let
      val mode =
        if kind = "gain" then 0
        else if kind = "split" then 1
        else if kind = "cover" then 2
        else
          MlError.fail (MlError.InvalidConfig,
            "importance kind must be \"gain\", \"split\", or \"cover\"")
      val acc = RealArray.array (nFeatures, 0.0)
      fun addTree tIdx =
        if tIdx >= Vector.length trees then ()
        else
          let
            val nodes = #nodes (Vector.sub (trees, tIdx))
            fun lp u =
              if u >= Vector.length nodes then ()
              else
                let val nd = Vector.sub (nodes, u)
                in
                  if #feature nd <> leafFeature then
                    let
                      val f = #feature nd
                      val w =
                        if mode = 0 then #gain nd
                        else if mode = 1 then 1.0
                        else #cover nd
                    in
                      RealArray.update (acc, f, RealArray.sub (acc, f) + w)
                    end
                  else ();
                  lp (u + 1)
                end
          in
            lp 0;
            addTree (tIdx + 1)
          end
      val () = addTree 0
      fun sumArr (f, s) =
        if f >= nFeatures then s else sumArr (f + 1, s + RealArray.sub (acc, f))
      val tot = sumArr (0, 0.0)
      val out =
        RealVector.tabulate (nFeatures, fn f =>
          if tot > 0.0 then RealArray.sub (acc, f) / tot else 0.0)
    in
      Tensor.fromRealVector ([nFeatures], out)
    end

  (* ---- Classifier Fit & Predict ---- *)

  fun fitClassifierWeighted (cfg : config) {x, y, sampleWeight, evalSet} : classifier_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
      val {classes, counts} = MlMatrix.validateLabels (n, y)
      val nClasses = Tensor.size classes
      val () =
        if nClasses < 2 then
          MlError.fail (MlError.InvalidLabel, "HistGbdtClassifier requires at least 2 distinct classes")
        else ()
      val wTensor = MlMatrix.validateWeights (n, sampleWeight)
      val needValFrac = Option.isSome (#earlyStoppingRounds cfg) andalso not (Option.isSome evalSet)
      val vcfg = validateConfig (cfg, p, needValFrac)

      val cv = Tensor.toVector classes
      val yvAll = Tensor.toVector y
      val wAll = Tensor.toRealVector wTensor

      (* Resolve training / validation split if earlyStoppingRounds is set *)
      val (xTrain, yTrainIdx, wTrain, xValOpt, yValIdxOpt, wValOpt) =
        case (#earlyStoppingRounds cfg, evalSet) of
          (SOME _, SOME (xvIn, yvIn)) =>
            let
              val (nVal, pVal) = MlMatrix.validateDense2d {allowNaN = true} xvIn
              val () =
                if pVal <> p then
                  MlError.fail (MlError.ShapeMismatch,
                    "evalSet feature count " ^ Int.toString pVal ^ " does not match " ^ Int.toString p)
                else ()
              val () =
                case Tensor.shape yvIn of
                  [m] =>
                    if m <> nVal then
                      MlError.fail (MlError.ShapeMismatch, "evalSet y length mismatch")
                    else ()
                | _ => MlError.fail (MlError.ShapeMismatch, "evalSet y must be 1-D")
              val yvRaw = Tensor.toVector yvIn
              val yValIdx = Vector.tabulate (nVal, fn i =>
                let val idx = bsearchI64 (cv, Vector.sub (yvRaw, i))
                in
                  if idx < 0 then
                    MlError.fail (MlError.InvalidLabel, "evalSet contains unseen class label")
                  else idx
                end)
              val yTrIdx = Vector.tabulate (n, fn i => bsearchI64 (cv, Vector.sub (yvAll, i)))
              val wVal = RealVector.tabulate (nVal, fn _ => 1.0)
            in
              (x, yTrIdx, wAll, SOME xvIn, SOME yValIdx, SOME wVal)
            end
        | (SOME _, NONE) =>
            let
              val cntVec = Tensor.toVector counts
              val canStrat = Vector.foldl (fn (c, ok) => ok andalso Int64.>= (c, Int64.fromInt 2)) true cntVec
              val split = MlSplit.trainTestIndices {
                nSamples = n,
                testSize = #valFraction cfg,
                stratify = if canStrat then SOME y else NONE,
                shuffle = true,
                seed = #seed cfg
              }
              val trIdx = #train split
              val vaIdx = #test split
              val xTr = MlMatrix.takeRows (x, trIdx)
              val xVa = MlMatrix.takeRows (x, vaIdx)
              val yTrRaw = Tensor.toVector (MlMatrix.takeLabels (y, trIdx))
              val yVaRaw = Tensor.toVector (MlMatrix.takeLabels (y, vaIdx))
              val yTrIdx = Vector.map (fn lbl => bsearchI64 (cv, lbl)) yTrRaw
              val yVaIdx = Vector.map (fn lbl => bsearchI64 (cv, lbl)) yVaRaw
              val wTr = Tensor.toRealVector (MlMatrix.takeTargets (wTensor, trIdx))
              val wVa = Tensor.toRealVector (MlMatrix.takeTargets (wTensor, vaIdx))
            in
              (xTr, yTrIdx, wTr, SOME xVa, SOME yVaIdx, SOME wVa)
            end
        | (NONE, _) =>
            let val yTrIdx = Vector.tabulate (n, fn i => bsearchI64 (cv, Vector.sub (yvAll, i)))
            in (x, yTrIdx, wAll, NONE, NONE, NONE) end

      val data = prepareData (xTrain, vcfg)
      val nTr = #n data
      val allTrIdx = Vector.tabulate (nTr, fn i => i)
      val xValRvOpt = Option.map (fn xv => Tensor.toRealVector (Tensor.contiguous xv)) xValOpt
      val nVal = case xValOpt of SOME xv => #1 (MlMatrix.validateDense2d {allowNaN = true} xv) | NONE => 0

      val lr = #learningRate cfg
      val nEst = #nEstimators cfg
      val isBinary = (nClasses = 2)
    in
      if isBinary then
        let
          fun calcPrior (i, posW, totW) =
            if i >= nTr then (posW, totW)
            else
              let val w = RealVector.sub (wTrain, i)
              in
                if Vector.sub (yTrainIdx, i) = 1 then calcPrior (i + 1, posW + w, totW + w)
                else calcPrior (i + 1, posW, totW + w)
              end
          val (posW, totW) = calcPrior (0, 0.0, 0.0)
          val rawP0 = if totW <= 0.0 then 0.5 else posW / totW
          val p0 = Real.max (1.0e~12, Real.min (1.0 - 1.0e~12, rawP0))
          val baseScore = Math.ln (p0 / (1.0 - p0))
          val rawTr = RealArray.array (nTr, baseScore)
          val gArr = RealArray.array (nTr, 0.0)
          val hArr = RealArray.array (nTr, 0.0)
          val rawVal = RealArray.array (nVal, baseScore)
          val xvTr = Tensor.toRealVector (Tensor.contiguous xTrain)

          fun evalValLogLoss () : real =
            case (yValIdxOpt, wValOpt) of
              (SOME yVi, SOME wVi) =>
                let
                  fun lp (i, lSum, wSum) =
                    if i >= nVal then
                      if wSum <= 0.0 then 0.0 else lSum / wSum
                    else
                      let
                        val z = RealArray.sub (rawVal, i)
                        val yi = if Vector.sub (yVi, i) = 1 then 1.0 else 0.0
                        val wi = RealVector.sub (wVi, i)
                        val loss = softplus z - yi * z
                      in
                        lp (i + 1, lSum + wi * loss, wSum + wi)
                      end
                in
                  lp (0, 0.0, 0.0)
                end
            | _ => 0.0

          fun boost (round, g, treesRev, bestLoss, bestRound, noImp) =
            if round >= nEst then
              let val allTrees = List.rev treesRev
              in
                case (#earlyStoppingRounds cfg, xValRvOpt) of
                  (SOME _, SOME _) => List.take (allTrees, bestRound + 1)
                | _ => allTrees
              end
            else
              let
                fun fillGH i =
                  if i >= nTr then ()
                  else
                    let
                      val pi = sigmoid (RealArray.sub (rawTr, i))
                      val yi = if Vector.sub (yTrainIdx, i) = 1 then 1.0 else 0.0
                      val wi = RealVector.sub (wTrain, i)
                    in
                      RealArray.update (gArr, i, wi * (pi - yi));
                      RealArray.update (hArr, i, wi * Real.max (1.0e~16, pi * (1.0 - pi)));
                      fillGH (i + 1)
                    end
                val () = fillGH 0
                val (tree, g') = buildTree (
                  data, vcfg, cfg, RealArray.vector gArr, RealArray.vector hArr,
                  RefineNewton, allTrIdx, g)
                val nodes = #nodes tree
                fun updTr i =
                  if i >= nTr then ()
                  else
                    (RealArray.update (rawTr, i, RealArray.sub (rawTr, i) + lr * traverseTree (nodes, xvTr, i * p));
                     updTr (i + 1))
                val () = updTr 0
                val treesRev' = tree :: treesRev
              in
                case (#earlyStoppingRounds cfg, xValRvOpt) of
                  (SOME patience, SOME xValRv) =>
                    let
                      fun updVal i =
                        if i >= nVal then ()
                        else
                          (RealArray.update (rawVal, i, RealArray.sub (rawVal, i) + lr * traverseTree (nodes, xValRv, i * p));
                           updVal (i + 1))
                      val () = updVal 0
                      val vLoss = evalValLogLoss ()
                      val improved =
                        not (Real.isFinite bestLoss)
                        orelse vLoss < bestLoss - 1.0e~12 * Real.abs bestLoss
                      val (bestLoss', bestRound', noImp') =
                        if improved then (vLoss, round, 0)
                        else (bestLoss, bestRound, noImp + 1)
                    in
                      if noImp' >= patience then
                        List.take (List.rev treesRev', bestRound' + 1)
                      else
                        boost (round + 1, g', treesRev', bestLoss', bestRound', noImp')
                    end
                | _ => boost (round + 1, g', treesRev', bestLoss, bestRound, noImp)
              end

          val trees = boost (0, Random.fromSeed (#seed cfg), [], Real.posInf, 0, 0)
        in
          {
            classes = classes,
            baseScores = Vector.fromList [baseScore],
            trees = Vector.fromList trees,
            nFeatures = p,
            learningRate = lr,
            isBinary = true
          }
        end
      else
        let
          val kCnt = RealArray.array (nClasses, 0.0)
          val totW = ref 0.0
          val () =
            let
              fun lp i =
                if i >= nTr then ()
                else
                  let
                    val ci = Vector.sub (yTrainIdx, i)
                    val wi = RealVector.sub (wTrain, i)
                  in
                    RealArray.update (kCnt, ci, RealArray.sub (kCnt, ci) + wi);
                    totW := !totW + wi;
                    lp (i + 1)
                  end
            in
              lp 0
            end
          val totWVal = !totW
          val baseScores = Vector.tabulate (nClasses, fn k =>
            let val pk = if totWVal <= 0.0 then 1.0 / Real.fromInt nClasses else RealArray.sub (kCnt, k) / totWVal
            in Math.ln (Real.max (1.0e~12, pk)) end)
          val rawTr = RealArray.array (nTr * nClasses, 0.0)
          val () =
            let
              fun initRow i =
                if i >= nTr then ()
                else
                  let
                    val base = i * nClasses
                    fun initC k =
                      if k >= nClasses then ()
                      else (RealArray.update (rawTr, base + k, Vector.sub (baseScores, k)); initC (k + 1))
                  in
                    initC 0;
                    initRow (i + 1)
                  end
            in
              initRow 0
            end
          val probTr = RealArray.array (nTr * nClasses, 0.0)
          val gArr = RealArray.array (nTr, 0.0)
          val hArr = RealArray.array (nTr, 0.0)

          val rawVal = RealArray.array (nVal * nClasses, 0.0)
          val () =
            let
              fun initRow i =
                if i >= nVal then ()
                else
                  let
                    val base = i * nClasses
                    fun initC k =
                      if k >= nClasses then ()
                      else (RealArray.update (rawVal, base + k, Vector.sub (baseScores, k)); initC (k + 1))
                  in
                    initC 0;
                    initRow (i + 1)
                  end
            in
              initRow 0
            end

          fun softmaxRow (src : RealArray.array, dst : RealArray.array, rowBase : int) : unit =
            let
              fun maxK (k, mx) =
                if k >= nClasses then mx
                else maxK (k + 1, Real.max (mx, RealArray.sub (src, rowBase + k)))
              val mx = maxK (1, RealArray.sub (src, rowBase))
              fun expSum (k, s) =
                if k >= nClasses then s
                else
                  let val e = Math.exp (RealArray.sub (src, rowBase + k) - mx)
                  in RealArray.update (dst, rowBase + k, e); expSum (k + 1, s + e) end
              val s = expSum (0, 0.0)
              fun norm k =
                if k >= nClasses then ()
                else (RealArray.update (dst, rowBase + k, RealArray.sub (dst, rowBase + k) / s); norm (k + 1))
            in
              norm 0
            end

          fun evalValMultiLoss () : real =
            case (yValIdxOpt, wValOpt) of
              (SOME yVi, SOME wVi) =>
                let
                  fun lp (i, lSum, wSum) =
                    if i >= nVal then
                      if wSum <= 0.0 then 0.0 else lSum / wSum
                    else
                      let
                        val base = i * nClasses
                        fun maxK (k, mx) =
                          if k >= nClasses then mx
                          else maxK (k + 1, Real.max (mx, RealArray.sub (rawVal, base + k)))
                        val mx = maxK (1, RealArray.sub (rawVal, base))
                        fun sumExp (k, s) =
                          if k >= nClasses then s
                          else sumExp (k + 1, s + Math.exp (RealArray.sub (rawVal, base + k) - mx))
                        val lse = mx + Math.ln (sumExp (0, 0.0))
                        val yi = Vector.sub (yVi, i)
                        val wi = RealVector.sub (wVi, i)
                        val loss = lse - RealArray.sub (rawVal, base + yi)
                      in
                        lp (i + 1, lSum + wi * loss, wSum + wi)
                      end
                in
                  lp (0, 0.0, 0.0)
                end
            | _ => 0.0

          val xvTr = Tensor.toRealVector (Tensor.contiguous xTrain)

          fun boost (round, g, treesRev, bestLoss, bestRound, noImp) =
            if round >= nEst then
              let val allTrees = List.rev treesRev
              in
                case (#earlyStoppingRounds cfg, xValRvOpt) of
                  (SOME _, SOME _) => List.take (allTrees, (bestRound + 1) * nClasses)
                | _ => allTrees
              end
            else
              let
                fun fillProb i =
                  if i >= nTr then ()
                  else (softmaxRow (rawTr, probTr, i * nClasses); fillProb (i + 1))
                val () = fillProb 0

                fun buildClasses (k, gCur, tRev) =
                  if k >= nClasses then (gCur, tRev)
                  else
                    let
                      fun fillGH i =
                        if i >= nTr then ()
                        else
                          let
                            val pik = RealArray.sub (probTr, i * nClasses + k)
                            val yik = if Vector.sub (yTrainIdx, i) = k then 1.0 else 0.0
                            val wi = RealVector.sub (wTrain, i)
                          in
                            RealArray.update (gArr, i, wi * (pik - yik));
                            RealArray.update (hArr, i, wi * Real.max (1.0e~16, 2.0 * pik * (1.0 - pik)));
                            fillGH (i + 1)
                          end
                      val () = fillGH 0
                      val (tree, gNext) = buildTree (
                        data, vcfg, cfg, RealArray.vector gArr, RealArray.vector hArr,
                        RefineNewton, allTrIdx, gCur)
                      val nodes = #nodes tree
                      fun updTr i =
                        if i >= nTr then ()
                        else
                          let val idx = i * nClasses + k
                          in
                            RealArray.update (rawTr, idx, RealArray.sub (rawTr, idx) + lr * traverseTree (nodes, xvTr, i * p));
                            updTr (i + 1)
                          end
                      val () = updTr 0
                      val () =
                        case xValRvOpt of
                          NONE => ()
                        | SOME xValRv =>
                            let
                              fun updVal i =
                                if i >= nVal then ()
                                else
                                  let val idx = i * nClasses + k
                                  in
                                    RealArray.update (rawVal, idx, RealArray.sub (rawVal, idx) + lr * traverseTree (nodes, xValRv, i * p));
                                    updVal (i + 1)
                                  end
                            in
                              updVal 0
                            end
                    in
                      buildClasses (k + 1, gNext, tree :: tRev)
                    end

                val (g', treesRev') = buildClasses (0, g, treesRev)
              in
                case (#earlyStoppingRounds cfg, xValRvOpt) of
                  (SOME patience, SOME _) =>
                    let
                      val vLoss = evalValMultiLoss ()
                      val improved =
                        not (Real.isFinite bestLoss)
                        orelse vLoss < bestLoss - 1.0e~12 * Real.abs bestLoss
                      val (bestLoss', bestRound', noImp') =
                        if improved then (vLoss, round, 0)
                        else (bestLoss, bestRound, noImp + 1)
                    in
                      if noImp' >= patience then
                        List.take (List.rev treesRev', (bestRound' + 1) * nClasses)
                      else
                        boost (round + 1, g', treesRev', bestLoss', bestRound', noImp')
                    end
                | _ => boost (round + 1, g', treesRev', bestLoss, bestRound, noImp)
              end

          val trees = boost (0, Random.fromSeed (#seed cfg), [], Real.posInf, 0, 0)
        in
          {
            classes = classes,
            baseScores = baseScores,
            trees = Vector.fromList trees,
            nFeatures = p,
            learningRate = lr,
            isBinary = false
          }
        end
    end

  fun fitClassifier (cfg : config) (x : Tensor.f64, y : Tensor.i64) : classifier_model =
    fitClassifierWeighted cfg {x = x, y = y, sampleWeight = NONE, evalSet = NONE}

  fun validatePredictX (nFeatures : int, x : Tensor.f64) : int * RealVector.vector =
    let
      val (m, p) = MlMatrix.validateDense2d {allowNaN = true} x
      val () =
        if p <> nFeatures then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString nFeatures ^ " features, got " ^ Int.toString p)
        else ()
    in
      (m, Tensor.toRealVector (Tensor.contiguous x))
    end

  fun rawMarginsClassifier (model : classifier_model, m : int, xv : RealVector.vector) : RealArray.array =
    let
      val p = #nFeatures model
      val lr = #learningRate model
      val trees = #trees model
      val nTrees = Vector.length trees
      val baseScores = #baseScores model
      val kOut = if #isBinary model then 1 else Tensor.size (#classes model)
      val out = RealArray.array (m * kOut, 0.0)
      val () =
        let
          fun initRow i =
            if i >= m then ()
            else
              let
                val base = i * kOut
                fun initK k =
                  if k >= kOut then ()
                  else (RealArray.update (out, base + k, Vector.sub (baseScores, k)); initK (k + 1))
              in
                initK 0;
                initRow (i + 1)
              end
        in
          initRow 0
        end
      fun addTree tIdx =
        if tIdx >= nTrees then ()
        else
          let
            val nodes = #nodes (Vector.sub (trees, tIdx))
            val cls = if #isBinary model then 0 else tIdx mod kOut
            fun lp i =
              if i >= m then ()
              else
                let val idx = i * kOut + cls
                in
                  RealArray.update (out, idx, RealArray.sub (out, idx) + lr * traverseTree (nodes, xv, i * p));
                  lp (i + 1)
                end
          in
            lp 0;
            addTree (tIdx + 1)
          end
      val () = addTree 0
    in
      out
    end

  fun probaFromMargins (isBinary : bool, nClasses : int, m : int, raw : RealArray.array) : RealVector.vector =
    let
      val out = RealArray.array (m * nClasses, 0.0)
      fun fillRow i =
        if i >= m then ()
        else if isBinary then
          let
            val p1 = sigmoid (RealArray.sub (raw, i))
            val p0 = 1.0 - p1
          in
            RealArray.update (out, i * 2, p0);
            RealArray.update (out, i * 2 + 1, p1);
            fillRow (i + 1)
          end
        else
          let
            val base = i * nClasses
            fun maxK (k, mx) =
              if k >= nClasses then mx
              else maxK (k + 1, Real.max (mx, RealArray.sub (raw, base + k)))
            val mx = maxK (1, RealArray.sub (raw, base))
            fun expSum (k, s) =
              if k >= nClasses then s
              else
                let val e = Math.exp (RealArray.sub (raw, base + k) - mx)
                in RealArray.update (out, base + k, e); expSum (k + 1, s + e) end
            val s = expSum (0, 0.0)
            fun norm k =
              if k >= nClasses then ()
              else (RealArray.update (out, base + k, RealArray.sub (out, base + k) / s); norm (k + 1))
          in
            norm 0;
            fillRow (i + 1)
          end
      val () = fillRow 0
    in
      RealArray.vector out
    end

  fun predictRawClassifier (model : classifier_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (m, xv) = validatePredictX (#nFeatures model, x)
      val raw = rawMarginsClassifier (model, m, xv)
      val kOut = if #isBinary model then 1 else Tensor.size (#classes model)
    in
      if #isBinary model then Tensor.fromRealVector ([m], RealArray.vector raw)
      else Tensor.fromRealVector ([m, kOut], RealArray.vector raw)
    end

  fun predictProba (model : classifier_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (m, xv) = validatePredictX (#nFeatures model, x)
      val nClasses = Tensor.size (#classes model)
      val raw = rawMarginsClassifier (model, m, xv)
      val probs = probaFromMargins (#isBinary model, nClasses, m, raw)
    in
      Tensor.fromRealVector ([m, nClasses], probs)
    end

  fun predictClassifier (model : classifier_model) (x : Tensor.f64) : Tensor.i64 =
    let
      val (m, xv) = validatePredictX (#nFeatures model, x)
      val nClasses = Tensor.size (#classes model)
      val raw = rawMarginsClassifier (model, m, xv)
      val probs = probaFromMargins (#isBinary model, nClasses, m, raw)
      val cv = Tensor.toVector (#classes model)
      val preds = Vector.tabulate (m, fn i =>
        let
          val base = i * nClasses
          fun best (k, bk, bv) =
            if k >= nClasses then Vector.sub (cv, bk)
            else
              let val v = RealVector.sub (probs, base + k)
              in if v > bv then best (k + 1, k, v) else best (k + 1, bk, bv) end
        in
          best (1, 0, RealVector.sub (probs, base))
        end)
    in
      Tensor.fromVector TensorDtype.i64 ([m], preds)
    end

  fun stagedPredictProba (model : classifier_model) (x : Tensor.f64) : Tensor.f64 list =
    let
      val p = #nFeatures model
      val (m, xv) = validatePredictX (p, x)
      val nClasses = Tensor.size (#classes model)
      val isBin = #isBinary model
      val kOut = if isBin then 1 else nClasses
      val trees = #trees model
      val nTrees = Vector.length trees
      val nRounds = nTrees div kOut
      val lr = #learningRate model
      val baseScores = #baseScores model
      val raw = RealArray.array (m * kOut, 0.0)
      val () =
        let
          fun initRow i =
            if i >= m then ()
            else
              let
                val base = i * kOut
                fun initK k =
                  if k >= kOut then ()
                  else (RealArray.update (raw, base + k, Vector.sub (baseScores, k)); initK (k + 1))
              in
                initK 0;
                initRow (i + 1)
              end
        in
          initRow 0
        end
      fun loopRound (r, accRev) =
        if r >= nRounds then List.rev accRev
        else
          let
            fun addK k =
              if k >= kOut then ()
              else
                let
                  val nodes = #nodes (Vector.sub (trees, r * kOut + k))
                  fun lp i =
                    if i >= m then ()
                    else
                      let val idx = i * kOut + k
                      in
                        RealArray.update (raw, idx, RealArray.sub (raw, idx) + lr * traverseTree (nodes, xv, i * p));
                        lp (i + 1)
                      end
                in
                  lp 0;
                  addK (k + 1)
                end
            val () = addK 0
            val probs = probaFromMargins (isBin, nClasses, m, raw)
            val stageT = Tensor.fromRealVector ([m, nClasses], probs)
          in
            loopRound (r + 1, stageT :: accRev)
          end
    in
      loopRound (0, [])
    end

  fun classifierTrees (model : classifier_model) = {
    classes = #classes model,
    baseScores = #baseScores model,
    trees = #trees model,
    nFeatures = #nFeatures model,
    learningRate = #learningRate model
  }

  fun classifierImportances {kind} (model : classifier_model) : Tensor.f64 =
    computeImportances (kind, #nFeatures model, #trees model)

  fun fromClassifierSpec {classes, baseScores, trees, nFeatures, learningRate} : classifier_model =
    let
      val lim = MlError.defaultLimits
      val () =
        if nFeatures < 1 then
          MlError.fail (MlError.InvalidInput, "nFeatures must be >= 1")
        else if nFeatures > #maxFeatures lim then
          MlError.fail (MlError.LimitExceeded, "nFeatures exceeds maxFeatures")
        else if not (Real.isFinite learningRate) then
          MlError.fail (MlError.NonFiniteInput, "learningRate must be finite")
        else if learningRate <= 0.0 then
          MlError.fail (MlError.InvalidConfig, "learningRate must be > 0")
        else ()
      val k = validateClassesTensor classes
      val nBase = Vector.length baseScores
      val isBinary =
        if k = 2 andalso nBase = 1 then true
        else if nBase = k then false
        else
          MlError.fail (MlError.ShapeMismatch,
            "baseScores length " ^ Int.toString nBase ^ " does not match class count " ^ Int.toString k)
      val () =
        Vector.app (fn b =>
          if not (Real.isFinite b) then
            MlError.fail (MlError.NonFiniteInput, "baseScores contains non-finite value")
          else ()) baseScores
      val nTrees = Vector.length trees
      val treesPerRound = if isBinary then 1 else k
      val () =
        if nTrees < 1 then
          MlError.fail (MlError.EmptyData, "trees vector must be non-empty")
        else if nTrees > #maxTrees lim then
          MlError.fail (MlError.LimitExceeded, "trees count exceeds maxTrees")
        else if nTrees mod treesPerRound <> 0 then
          MlError.fail (MlError.ShapeMismatch,
            "trees length must be a multiple of treesPerRound (" ^ Int.toString treesPerRound ^ ")")
        else ()
      val () = Vector.app (fn t => validateGbdtTree (nFeatures, t)) trees
    in
      {
        classes = Tensor.contiguous classes,
        baseScores = baseScores,
        trees = trees,
        nFeatures = nFeatures,
        learningRate = learningRate,
        isBinary = isBinary
      }
    end

  (* ---- Regressor Fit & Predict ---- *)

  fun fitRegressorWeighted {config = cfg, loss} {x, y, sampleWeight, evalSet} : regressor_model =
    let
      val () = validateRegressionLoss loss
      val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
      val () = MlMatrix.validateTarget1d (n, y)
      val yvAll = Tensor.toRealVector (Tensor.contiguous y)
      val () =
        case loss of
          Poisson =>
            let
              fun chk i =
                if i >= n then ()
                else if RealVector.sub (yvAll, i) < 0.0 then
                  MlError.fail (MlError.InvalidInput, "Poisson loss requires non-negative targets")
                else chk (i + 1)
            in chk 0 end
        | _ => ()
      val wTensor = MlMatrix.validateWeights (n, sampleWeight)
      val needValFrac = Option.isSome (#earlyStoppingRounds cfg) andalso not (Option.isSome evalSet)
      val vcfg = validateConfig (cfg, p, needValFrac)
      val wAll = Tensor.toRealVector wTensor

      val (xTrain, yTrain, wTrain, xValOpt, yValOpt, wValOpt) =
        case (#earlyStoppingRounds cfg, evalSet) of
          (SOME _, SOME (xvIn, yvIn)) =>
            let
              val (nVal, pVal) = MlMatrix.validateDense2d {allowNaN = true} xvIn
              val () =
                if pVal <> p then
                  MlError.fail (MlError.ShapeMismatch,
                    "evalSet feature count " ^ Int.toString pVal ^ " does not match " ^ Int.toString p)
                else ()
              val () = MlMatrix.validateTarget1d (nVal, yvIn)
              val yV = Tensor.toRealVector (Tensor.contiguous yvIn)
              val () =
                case loss of
                  Poisson =>
                    let
                      fun chk i =
                        if i >= nVal then ()
                        else if RealVector.sub (yV, i) < 0.0 then
                          MlError.fail (MlError.InvalidInput, "Poisson evalSet y must be non-negative")
                        else chk (i + 1)
                    in chk 0 end
                | _ => ()
              val wV = RealVector.tabulate (nVal, fn _ => 1.0)
            in
              (x, yvAll, wAll, SOME xvIn, SOME yV, SOME wV)
            end
        | (SOME _, NONE) =>
            let
              val split = MlSplit.trainTestIndices {
                nSamples = n,
                testSize = #valFraction cfg,
                stratify = NONE,
                shuffle = true,
                seed = #seed cfg
              }
              val trIdx = #train split
              val vaIdx = #test split
              val xTr = MlMatrix.takeRows (x, trIdx)
              val xVa = MlMatrix.takeRows (x, vaIdx)
              val yTr = Tensor.toRealVector (MlMatrix.takeTargets (y, trIdx))
              val yVa = Tensor.toRealVector (MlMatrix.takeTargets (y, vaIdx))
              val wTr = Tensor.toRealVector (MlMatrix.takeTargets (wTensor, trIdx))
              val wVa = Tensor.toRealVector (MlMatrix.takeTargets (wTensor, vaIdx))
            in
              (xTr, yTr, wTr, SOME xVa, SOME yVa, SOME wVa)
            end
        | (NONE, _) => (x, yvAll, wAll, NONE, NONE, NONE)

      val data = prepareData (xTrain, vcfg)
      val nTr = #n data
      val allTrIdx = Vector.tabulate (nTr, fn i => i)
      val allTrArr = Array.tabulate (nTr, fn i => i)
      val xValRvOpt = Option.map (fn xv => Tensor.toRealVector (Tensor.contiguous xv)) xValOpt
      val nVal = case xValOpt of SOME xv => #1 (MlMatrix.validateDense2d {allowNaN = true} xv) | NONE => 0

      val lr = #learningRate cfg
      val nEst = #nEstimators cfg

      fun weightedMean () =
        let
          fun lp (i, s, ws) =
            if i >= nTr then
              if ws <= 0.0 then 0.0 else s / ws
            else
              let val wi = RealVector.sub (wTrain, i)
              in lp (i + 1, s + wi * RealVector.sub (yTrain, i), ws + wi) end
        in
          lp (0, 0.0, 0.0)
        end

      val baseScore =
        case loss of
          SquaredError => weightedMean ()
        | AbsoluteError => weightedQuantile (0.5, yTrain, wTrain, allTrArr, 0, nTr)
        | Huber _ => weightedQuantile (0.5, yTrain, wTrain, allTrArr, 0, nTr)
        | Quantile alpha => weightedQuantile (alpha, yTrain, wTrain, allTrArr, 0, nTr)
        | Poisson => Math.ln (Real.max (1.0e~12, weightedMean ()))
        | _ => 0.0

      val rawTr = RealArray.array (nTr, baseScore)
      val resTr = RealArray.array (nTr, 0.0)
      val gArr = RealArray.array (nTr, 0.0)
      val hArr = RealArray.array (nTr, 0.0)
      val rawVal = RealArray.array (nVal, baseScore)

      fun evalValLoss () : real =
        case (yValOpt, wValOpt) of
          (SOME yV, SOME wV) =>
            let
              fun lp (i, lSum, wSum) =
                if i >= nVal then
                  if wSum <= 0.0 then 0.0 else lSum / wSum
                else
                  let
                    val yhat = RealArray.sub (rawVal, i)
                    val yi = RealVector.sub (yV, i)
                    val wi = RealVector.sub (wV, i)
                    val r = yhat - yi
                    val l =
                      case loss of
                        SquaredError => 0.5 * r * r
                      | AbsoluteError => Real.abs r
                      | Huber delta =>
                          let val ar = Real.abs r
                          in if ar <= delta then 0.5 * r * r else delta * (ar - 0.5 * delta) end
                      | Quantile alpha =>
                          if yi >= yhat then alpha * (yi - yhat) else (1.0 - alpha) * (yhat - yi)
                      | Poisson => safeExp yhat - yi * yhat
                      | _ => 0.0
                  in
                    lp (i + 1, lSum + wi * l, wSum + wi)
                  end
            in
              lp (0, 0.0, 0.0)
            end
        | _ => 0.0

      val xvTr = Tensor.toRealVector (Tensor.contiguous xTrain)

      fun boost (round, g, treesRev, bestLoss, bestRound, noImp) =
        if round >= nEst then
          let val allTrees = List.rev treesRev
          in
            case (#earlyStoppingRounds cfg, xValRvOpt) of
              (SOME _, SOME _) => List.take (allTrees, bestRound + 1)
            | _ => allTrees
          end
        else
          let
            fun fillGH i =
              if i >= nTr then ()
              else
                let
                  val yhat = RealArray.sub (rawTr, i)
                  val yi = RealVector.sub (yTrain, i)
                  val wi = RealVector.sub (wTrain, i)
                  val r = yhat - yi
                  val (gi, hi) =
                    case loss of
                      SquaredError => (wi * r, wi)
                    | AbsoluteError =>
                        let val sgn = if r > 0.0 then 1.0 else if r < 0.0 then ~1.0 else 0.0
                        in (wi * sgn, wi) end
                    | Huber delta =>
                        let
                          val g1 =
                            if Real.abs r <= delta then r
                            else if r > 0.0 then delta
                            else ~delta
                        in (wi * g1, wi) end
                    | Quantile alpha =>
                        let
                          val g1 =
                            if yi > yhat then ~alpha
                            else if yi < yhat then 1.0 - alpha
                            else 0.0
                        in (wi * g1, wi) end
                    | Poisson =>
                        let val mu = safeExp yhat
                        in (wi * (mu - yi), wi * Real.max (1.0e~16, mu)) end
                    | _ => (0.0, wi)
                in
                  RealArray.update (resTr, i, yi - yhat);
                  RealArray.update (gArr, i, gi);
                  RealArray.update (hArr, i, hi);
                  fillGH (i + 1)
                end
            val () = fillGH 0
            val refine =
              case loss of
                AbsoluteError => RefineQuantile (0.5, RealArray.vector resTr, wTrain)
              | Quantile alpha => RefineQuantile (alpha, RealArray.vector resTr, wTrain)
              | _ => RefineNewton
            val (tree, g') = buildTree (
              data, vcfg, cfg, RealArray.vector gArr, RealArray.vector hArr,
              refine, allTrIdx, g)
            val nodes = #nodes tree
            fun updTr i =
              if i >= nTr then ()
              else
                (RealArray.update (rawTr, i, RealArray.sub (rawTr, i) + lr * traverseTree (nodes, xvTr, i * p));
                 updTr (i + 1))
            val () = updTr 0
            val treesRev' = tree :: treesRev
          in
            case (#earlyStoppingRounds cfg, xValRvOpt) of
              (SOME patience, SOME xValRv) =>
                let
                  fun updVal i =
                    if i >= nVal then ()
                    else
                      (RealArray.update (rawVal, i, RealArray.sub (rawVal, i) + lr * traverseTree (nodes, xValRv, i * p));
                       updVal (i + 1))
                  val () = updVal 0
                  val vLoss = evalValLoss ()
                  val improved =
                    not (Real.isFinite bestLoss)
                    orelse vLoss < bestLoss - 1.0e~12 * Real.abs bestLoss
                  val (bestLoss', bestRound', noImp') =
                    if improved then (vLoss, round, 0)
                    else (bestLoss, bestRound, noImp + 1)
                in
                  if noImp' >= patience then
                    List.take (List.rev treesRev', bestRound' + 1)
                  else
                    boost (round + 1, g', treesRev', bestLoss', bestRound', noImp')
                end
            | _ => boost (round + 1, g', treesRev', bestLoss, bestRound, noImp)
          end

      val trees = boost (0, Random.fromSeed (#seed cfg), [], Real.posInf, 0, 0)
    in
      {
        baseScore = baseScore,
        trees = Vector.fromList trees,
        nFeatures = p,
        learningRate = lr,
        loss = loss
      }
    end

  fun fitRegressor (spec : {config : config, loss : loss_fn}) (x : Tensor.f64, y : Tensor.f64) : regressor_model =
    fitRegressorWeighted spec {x = x, y = y, sampleWeight = NONE, evalSet = NONE}

  fun predictRawTrees (baseScore : real, lr : real, trees : gbdt_tree vector,
                       nFeatures : int, x : Tensor.f64) : int * RealArray.array =
    let
      val (m, xv) = validatePredictX (nFeatures, x)
      val out = RealArray.array (m, baseScore)
      val nTrees = Vector.length trees
      fun addTree tIdx =
        if tIdx >= nTrees then ()
        else
          let
            val nodes = #nodes (Vector.sub (trees, tIdx))
            fun lp i =
              if i >= m then ()
              else
                (RealArray.update (out, i, RealArray.sub (out, i) + lr * traverseTree (nodes, xv, i * nFeatures));
                 lp (i + 1))
          in
            lp 0;
            addTree (tIdx + 1)
          end
      val () = addTree 0
    in
      (m, out)
    end

  fun applyRegLink (loss : loss_fn, raw : real) : real =
    case loss of
      Poisson => safeExp raw
    | _ => raw

  fun predictRegressor (model : regressor_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (m, out) = predictRawTrees (#baseScore model, #learningRate model, #trees model, #nFeatures model, x)
      val loss = #loss model
      val vec = RealVector.tabulate (m, fn i => applyRegLink (loss, RealArray.sub (out, i)))
    in
      Tensor.fromRealVector ([m], vec)
    end

  fun stagedPredictRegressor (model : regressor_model) (x : Tensor.f64) : Tensor.f64 list =
    let
      val p = #nFeatures model
      val (m, xv) = validatePredictX (p, x)
      val trees = #trees model
      val nTrees = Vector.length trees
      val lr = #learningRate model
      val loss = #loss model
      val acc = RealArray.array (m, #baseScore model)
      fun lp (tIdx, resRev) =
        if tIdx >= nTrees then List.rev resRev
        else
          let
            val nodes = #nodes (Vector.sub (trees, tIdx))
            fun upd i =
              if i >= m then ()
              else
                (RealArray.update (acc, i, RealArray.sub (acc, i) + lr * traverseTree (nodes, xv, i * p));
                 upd (i + 1))
            val () = upd 0
            val stageT = Tensor.fromRealVector ([m],
              RealVector.tabulate (m, fn i => applyRegLink (loss, RealArray.sub (acc, i))))
          in
            lp (tIdx + 1, stageT :: resRev)
          end
    in
      lp (0, [])
    end

  fun regressorTrees (model : regressor_model) = {
    baseScore = #baseScore model,
    trees = #trees model,
    nFeatures = #nFeatures model,
    learningRate = #learningRate model,
    loss = #loss model
  }

  fun regressorImportances {kind} (model : regressor_model) : Tensor.f64 =
    computeImportances (kind, #nFeatures model, #trees model)

  fun fromRegressorSpec {baseScore, trees, nFeatures, learningRate, loss} : regressor_model =
    let
      val lim = MlError.defaultLimits
      val () = validateRegressionLoss loss
      val () =
        if nFeatures < 1 then
          MlError.fail (MlError.InvalidInput, "nFeatures must be >= 1")
        else if nFeatures > #maxFeatures lim then
          MlError.fail (MlError.LimitExceeded, "nFeatures exceeds maxFeatures")
        else if not (Real.isFinite baseScore) orelse not (Real.isFinite learningRate) then
          MlError.fail (MlError.NonFiniteInput, "baseScore and learningRate must be finite")
        else if learningRate <= 0.0 then
          MlError.fail (MlError.InvalidConfig, "learningRate must be > 0")
        else ()
      val nTrees = Vector.length trees
      val () =
        if nTrees < 1 then
          MlError.fail (MlError.EmptyData, "trees vector must be non-empty")
        else if nTrees > #maxTrees lim then
          MlError.fail (MlError.LimitExceeded, "trees count exceeds maxTrees")
        else ()
      val () = Vector.app (fn t => validateGbdtTree (nFeatures, t)) trees
    in
      {
        baseScore = baseScore,
        trees = trees,
        nFeatures = nFeatures,
        learningRate = learningRate,
        loss = loss
      }
    end

  (* ---- Ranker (LambdaMART Pairwise NDCG) ---- *)

  fun fitRanker (cfg : config) {x, y, groups} : ranker_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
      val () = MlMatrix.validateTarget1d (n, y)
      val yv = Tensor.toRealVector (Tensor.contiguous y)
      val () =
        let
          fun chkY i =
            if i >= n then ()
            else if RealVector.sub (yv, i) < 0.0 then
              MlError.fail (MlError.InvalidInput, "LambdaRank requires non-negative relevance labels")
            else chkY (i + 1)
        in chkY 0 end
      val nGroups = Vector.length groups
      val () =
        if nGroups = 0 then
          MlError.fail (MlError.EmptyData, "groups must be non-empty")
        else
          let
            fun chkG (q, sumG) =
              if q >= nGroups then sumG
              else
                let val gsz = Vector.sub (groups, q)
                in
                  if gsz < 1 then
                    MlError.fail (MlError.InvalidInput, "group sizes must be >= 1")
                  else chkG (q + 1, sumG + gsz)
                end
            val tot = chkG (0, 0)
          in
            if tot <> n then
              MlError.fail (MlError.ShapeMismatch,
                "sum of group sizes (" ^ Int.toString tot ^ ") does not match sample count (" ^ Int.toString n ^ ")")
            else ()
          end
      val vcfg = validateConfig (cfg, p, false)
      val data = prepareData (x, vcfg)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val allIdx = Vector.tabulate (n, fn i => i)
      val lr = #learningRate cfg
      val nEst = #nEstimators cfg
      val baseScore = 0.0

      (* Precompute group offsets and IDCG per group *)
      val groupOffsets = Array.array (nGroups, 0)
      val groupIdcgs = RealArray.array (nGroups, 0.0)
      val maxGsz =
        let
          fun lp (q, off, mx) =
            if q >= nGroups then mx
            else
              let
                val gsz = Vector.sub (groups, q)
                val () = Array.update (groupOffsets, q, off)
                val arr = Array.tabulate (gsz, fn i => off + i)
                val () = ArraySort.sort (fn (a, b) =>
                  Real.compare (RealVector.sub (yv, b), RealVector.sub (yv, a))) arr
                fun idcg (r, acc) =
                  if r >= gsz then acc
                  else
                    let
                      val rel = RealVector.sub (yv, Array.sub (arr, r))
                      val gain = Math.pow (2.0, Real.min (30.0, rel)) - 1.0
                      val disc = log2 (Real.fromInt (r + 2))
                    in
                      idcg (r + 1, acc + gain / disc)
                    end
                val () = RealArray.update (groupIdcgs, q, idcg (0, 0.0))
              in
                lp (q + 1, off + gsz, Int.max (mx, gsz))
              end
        in
          lp (0, 0, 1)
        end

      val rawScores = RealArray.array (n, baseScore)
      val gArr = RealArray.array (n, 0.0)
      val hArr = RealArray.array (n, 0.0)
      val grpOrder = Array.array (maxGsz, 0)
      val tmpOrd = Array.array (maxGsz, 0)
      val grpRank = Array.array (n, 0)

      fun computeLambdaGradients () : unit =
        let
          fun rst i =
            if i >= n then ()
            else (RealArray.update (gArr, i, 0.0); RealArray.update (hArr, i, 0.0); rst (i + 1))
          val () = rst 0
          fun lpGroup q =
            if q >= nGroups then ()
            else
              let
                val gsz = Vector.sub (groups, q)
                val off = Array.sub (groupOffsets, q)
                val idcg = RealArray.sub (groupIdcgs, q)
              in
                if gsz >= 2 andalso idcg > 0.0 then
                  let
                    fun initOrd k =
                      if k >= gsz then ()
                      else (Array.update (grpOrder, k, off + k); initOrd (k + 1))
                    val () = initOrd 0
                    val () = sortIntSlice (fn (a, b) =>
                      case Real.compare (RealArray.sub (rawScores, b), RealArray.sub (rawScores, a)) of
                        EQUAL => Int.compare (a, b)
                      | ord => ord) (grpOrder, 0, gsz - 1) tmpOrd
                    fun setRnk k =
                      if k >= gsz then ()
                      else (Array.update (grpRank, Array.sub (grpOrder, k), k); setRnk (k + 1))
                    val () = setRnk 0
                    fun gainOf rel = Math.pow (2.0, Real.min (30.0, rel)) - 1.0
                    fun discOf r = 1.0 / log2 (Real.fromInt (r + 2))
                    fun pairI a =
                      if a >= gsz then ()
                      else
                        let
                          val i = off + a
                          val yi = RealVector.sub (yv, i)
                          val giGain = gainOf yi
                          val di = discOf (Array.sub (grpRank, i))
                          val si = RealArray.sub (rawScores, i)
                          fun pairJ b =
                            if b >= gsz then ()
                            else
                              let
                                val j = off + b
                                val yj = RealVector.sub (yv, j)
                              in
                                if yi > yj then
                                  let
                                    val gjGain = gainOf yj
                                    val dj = discOf (Array.sub (grpRank, j))
                                    val deltaNdcg = Real.abs ((giGain - gjGain) * (di - dj)) / idcg
                                    val rho = sigmoid (RealArray.sub (rawScores, j) - si)
                                    val lam = ~(rho * deltaNdcg)
                                    val w = Real.max (1.0e~16, rho * (1.0 - rho) * deltaNdcg)
                                  in
                                    RealArray.update (gArr, i, RealArray.sub (gArr, i) + lam);
                                    RealArray.update (gArr, j, RealArray.sub (gArr, j) - lam);
                                    RealArray.update (hArr, i, RealArray.sub (hArr, i) + w);
                                    RealArray.update (hArr, j, RealArray.sub (hArr, j) + w)
                                  end
                                else ();
                                pairJ (b + 1)
                              end
                        in
                          pairJ 0;
                          pairI (a + 1)
                        end
                  in
                    pairI 0
                  end
                else ();
                lpGroup (q + 1)
              end
        in
          lpGroup 0
        end

      fun boost (round, g, treesRev) =
        if round >= nEst then List.rev treesRev
        else
          let
            val () = computeLambdaGradients ()
            val (tree, g') = buildTree (
              data, vcfg, cfg, RealArray.vector gArr, RealArray.vector hArr,
              RefineNewton, allIdx, g)
            val nodes = #nodes tree
            fun upd i =
              if i >= n then ()
              else
                (RealArray.update (rawScores, i, RealArray.sub (rawScores, i) + lr * traverseTree (nodes, xv, i * p));
                 upd (i + 1))
            val () = upd 0
          in
            boost (round + 1, g', tree :: treesRev)
          end

      val trees = boost (0, Random.fromSeed (#seed cfg), [])
    in
      {
        baseScore = baseScore,
        trees = Vector.fromList trees,
        nFeatures = p,
        learningRate = lr
      }
    end

  fun predictRanker (model : ranker_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (m, out) = predictRawTrees (#baseScore model, #learningRate model, #trees model, #nFeatures model, x)
    in
      Tensor.fromRealVector ([m], RealArray.vector out)
    end

  (* ---- First-class MlPipe Adapters ---- *)

  fun asClassifier (cfg : config) : MlPipe.classifier_spec = {
    name = "HistGbdtClassifier",
    fit = fn (x, y, wOpt) =>
      let
        val m = fitClassifierWeighted cfg {x = x, y = y, sampleWeight = wOpt, evalSet = NONE}
      in {
        name = "HistGbdtClassifier",
        classes = #classes m,
        predict = predictClassifier m,
        predictProba = SOME (predictProba m),
        decisionFunction = SOME (predictRawClassifier m)
      } end
  }

  fun asRegressor ({config = cfg, loss} : {config : config, loss : loss_fn}) : MlPipe.regressor_spec = {
    name = "HistGbdtRegressor",
    fit = fn (x, y, wOpt) =>
      let
        val m = fitRegressorWeighted {config = cfg, loss = loss}
          {x = x, y = y, sampleWeight = wOpt, evalSet = NONE}
      in {
        name = "HistGbdtRegressor",
        predict = predictRegressor m
      } end
  }
end
