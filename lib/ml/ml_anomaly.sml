(* Anomaly and outlier detection algorithms: Isolation Forest, Local Outlier
   Factor, FastMCD Elliptic Envelope, and One-Class SVM pipeline adapter.

   Implements: ML_ANOMALY *)
structure MlAnomaly :> ML_ANOMALY =
struct
  type itree_node = {
    feature : int,
    splitVal : real,
    leftChild : int,
    rightChild : int,
    size : int
  }

  type itree = {
    maxSamples : int,
    nodes : itree_node vector
  }

  type iforest_config = {
    nEstimators : int,
    maxSamples : int option,
    contamination : real option,
    maxFeatures : real,
    bootstrap : bool,
    seed : Word64.word
  }

  type lof_config = {
    nNeighbors : int,
    algo : MlNeighbors.neighbor_algo,
    metric : MlNeighbors.distance_metric,
    leafSize : int,
    contamination : real option,
    novelty : bool
  }

  type elliptic_envelope_config = {
    contamination : real,
    supportFraction : real option,
    assumeCentered : bool,
    seed : Word64.word
  }

  type iforest_model = {
    trees : itree vector,
    maxSamples : int,
    nFeatures : int,
    offset : real
  }

  type lof_model = {
    index : MlNeighbors.index,
    nTrain : int,
    nFeatures : int,
    kEff : int,
    kDist : RealVector.vector,
    lrd : RealVector.vector,
    negLof : Tensor.f64,
    offset : real,
    novelty : bool
  }

  type elliptic_envelope_model = {
    location : Tensor.f64,
    covariance : Tensor.f64,
    precision : Tensor.f64,
    offset : real,
    support : Tensor.mask,
    nFeatures : int
  }

  val defaultIForestConfig : iforest_config = {
    nEstimators = 100,
    maxSamples = NONE,
    contamination = NONE,
    maxFeatures = 1.0,
    bootstrap = false,
    seed = 0w42
  }

  val defaultLofConfig : lof_config = {
    nNeighbors = 20,
    algo = MlNeighbors.AutoAlgo,
    metric = MlNeighbors.MetricEuclidean,
    leafSize = 30,
    contamination = NONE,
    novelty = false
  }

  val defaultEllipticEnvelopeConfig : elliptic_envelope_config = {
    contamination = 0.1,
    supportFraction = NONE,
    assumeCentered = false,
    seed = 0w42
  }

  (* ---- Shared Helpers ---- *)

  val eulerMascheroni : real = 0.57721566490153286061

  fun harmonicNumber (k : int) : real =
    if k <= 0 then 0.0
    else if k <= 1024 then
      let
        fun lp (i, acc) =
          if i > k then acc
          else lp (i + 1, acc + 1.0 / Real.fromInt i)
      in
        lp (1, 0.0)
      end
    else
      let
        val fk = Real.fromInt k
        val inv = 1.0 / fk
        val inv2 = inv * inv
      in
        Math.ln fk + eulerMascheroni + 0.5 * inv - (inv2 / 12.0) + (inv2 * inv2 / 120.0)
      end

  fun avgPathLength (n : int) : real =
    if n <= 1 then 0.0
    else if n = 2 then 1.0
    else
      2.0 * harmonicNumber (n - 1) - 2.0 * Real.fromInt (n - 1) / Real.fromInt n

  fun checkFinite (what : string, v : real) : unit =
    if not (Real.isFinite v) then
      MlError.fail (MlError.NonFiniteInput, what ^ " must be finite")
    else ()

  fun checkContamination (what : string, cOpt : real option) : unit =
    case cOpt of
      NONE => ()
    | SOME c =>
        (checkFinite (what, c);
         if c <= 0.0 orelse c > 0.5 then
           MlError.fail (MlError.InvalidConfig, what ^ " must be in (0.0, 0.5]")
         else ())

  fun checkFeatureMatch (expected : int, actual : int, whereStr : string) : unit =
    if expected <> actual then
      MlError.fail (MlError.ShapeMismatch,
        whereStr ^ ": expected " ^ Int.toString expected ^
        " features, got " ^ Int.toString actual)
    else ()

  fun sortRealsAsc (xs : real list) : real list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) = if x <= y then x :: merge (xs, y :: ys) else y :: merge (x :: xs, ys)
      fun ms [] = []
        | ms [x] = [x]
        | ms ls = let val h = List.length ls div 2 in merge (ms (List.take (ls, h)), ms (List.drop (ls, h))) end
    in ms xs end

  fun linearQuantile (vals : RealVector.vector, q : real) : real =
    let
      val n = RealVector.length vals
      val sorted = Vector.fromList (sortRealsAsc (List.tabulate (n, fn i => RealVector.sub (vals, i))))
      val pos = q * Real.fromInt (n - 1)
      val lo = Real.floor pos
      val hi = Int.min (n - 1, lo + 1)
      val frac = pos - Real.fromInt lo
    in
      (1.0 - frac) * Vector.sub (sorted, lo) + frac * Vector.sub (sorted, hi)
    end

  (* ---- 1. Isolation Forest ---- *)

  fun ceilLog2 (n : int) : int =
    let
      fun lp (p, d) = if p >= n then d else lp (p * 2, d + 1)
    in
      Int.max (1, lp (1, 0))
    end

  fun buildITree (xv : RealVector.vector, p : int, rowIdxs : int vector,
                  featPool : int vector, maxDepth : int, maxSamples : int,
                  gen0 : Random.gen) : itree * Random.gen =
    let
      val nFeatPool = Vector.length featPool
      val mInit = Vector.length rowIdxs
      val leafStub : itree_node = {feature = ~1, splitVal = 0.0, leftChild = ~1, rightChild = ~1, size = 0}
      val nodeBuf = Array.array (Int.max (1, 2 * mInit), leafStub)
      val nNodes = ref 0
      val genRef = ref gen0

      fun allocNode (nd : itree_node) : int =
        let val id = !nNodes
        in
          Array.update (nodeBuf, id, nd);
          nNodes := id + 1;
          id
        end

      fun shuffleFeats () : int array =
        let
          val arr = Array.tabulate (nFeatPool, fn i => Vector.sub (featPool, i))
          fun shuf i =
            if i <= 0 then ()
            else
              let
                val (jw, g') = Random.below (Word64.fromInt (i + 1)) (!genRef)
                val j = Word64.toInt jw
                val tmp = Array.sub (arr, i)
              in
                genRef := g';
                Array.update (arr, i, Array.sub (arr, j));
                Array.update (arr, j, tmp);
                shuf (i - 1)
              end
        in
          shuf (nFeatPool - 1);
          arr
        end

      fun buildNode (pts : int list, sz : int, depth : int) : int =
        if depth >= maxDepth orelse sz <= 1 then
          allocNode {feature = ~1, splitVal = 0.0, leftChild = ~1, rightChild = ~1, size = sz}
        else
          let
            val candFeats = shuffleFeats ()
            fun findSplit fPos =
              if fPos >= nFeatPool then NONE
              else
                let
                  val feat = Array.sub (candFeats, fPos)
                  val firstV = RealVector.sub (xv, hd pts * p + feat)
                  fun minMax ([], mn, mx) = (mn, mx)
                    | minMax (r :: rs, mn, mx) =
                        let val v = RealVector.sub (xv, r * p + feat)
                        in minMax (rs, Real.min (mn, v), Real.max (mx, v)) end
                  val (mn, mx) = minMax (tl pts, firstV, firstV)
                in
                  if mn < mx then SOME (feat, mn, mx)
                  else findSplit (fPos + 1)
                end
          in
            case findSplit 0 of
              NONE =>
                allocNode {feature = ~1, splitVal = 0.0, leftChild = ~1, rightChild = ~1, size = sz}
            | SOME (feat, mn, mx) =>
                let
                  val (u, g') = Random.real (!genRef)
                  val () = genRef := g'
                  val splitV0 = (1.0 - u) * mn + u * mx
                  val splitV =
                    if splitV0 <= mn orelse not (Real.isFinite splitV0) then mx
                    else splitV0
                  val (lPts, lSz, rPts, rSz) =
                    List.foldl (fn (r, (lp, ls, rp, rs)) =>
                      if RealVector.sub (xv, r * p + feat) < splitV then (r :: lp, ls + 1, rp, rs)
                      else (lp, ls, r :: rp, rs + 1)) ([], 0, [], 0) pts
                in
                  if lSz = 0 orelse rSz = 0 then
                    allocNode {feature = ~1, splitVal = 0.0, leftChild = ~1, rightChild = ~1, size = sz}
                  else
                    let
                      val nodeId = allocNode {feature = feat, splitVal = splitV, leftChild = ~1, rightChild = ~1, size = sz}
                      val lId = buildNode (lPts, lSz, depth + 1)
                      val rId = buildNode (rPts, rSz, depth + 1)
                    in
                      Array.update (nodeBuf, nodeId,
                        {feature = feat, splitVal = splitV, leftChild = lId, rightChild = rId, size = sz});
                      nodeId
                    end
                end
          end

      val ptsList = List.tabulate (mInit, fn i => Vector.sub (rowIdxs, i))
      val _ = buildNode (ptsList, mInit, 0)
      val nodesVec = Vector.tabulate (!nNodes, fn i => Array.sub (nodeBuf, i))
    in
      ({maxSamples = maxSamples, nodes = nodesVec}, !genRef)
    end

  fun pathLengthTree (tree : itree, xv : RealVector.vector, xOff : int) : real =
    let
      val nodes = #nodes tree
      fun walk (idx : int, depth : int) : real =
        let val nd = Vector.sub (nodes, idx)
        in
          if #feature nd < 0 then
            Real.fromInt depth + avgPathLength (#size nd)
          else if RealVector.sub (xv, xOff + #feature nd) < #splitVal nd then
            walk (#leftChild nd, depth + 1)
          else
            walk (#rightChild nd, depth + 1)
        end
    in
      walk (0, 0)
    end

  fun scoreSamplesIForestCore (trees : itree vector, maxSamples : int, xv : RealVector.vector, n : int, p : int) : RealVector.vector =
    let
      val nTrees = Real.fromInt (Vector.length trees)
      val cPsi = avgPathLength maxSamples
    in
      if cPsi <= 0.0 then
        RealVector.tabulate (n, fn _ => ~0.5)
      else
        let
          val invDen = 1.0 / (nTrees * cPsi)
        in
          RealVector.tabulate (n, fn i =>
            let
              val xOff = i * p
              val sumDepth = Vector.foldl (fn (t, acc) => acc + pathLengthTree (t, xv, xOff)) 0.0 trees
            in
              ~ (Math.pow (2.0, ~ (sumDepth * invDen)))
            end)
        end
    end

  fun fitIForest (cfg : iforest_config) (x : Tensor.f64) : iforest_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val nEst = #nEstimators cfg
      val () =
        if nEst <= 0 then MlError.fail (MlError.InvalidConfig, "IForest nEstimators must be > 0")
        else if nEst > #maxTrees MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "IForest nEstimators exceeds maxTrees")
        else ()
      val () =
        (checkFinite ("IForest maxFeatures", #maxFeatures cfg);
         if #maxFeatures cfg <= 0.0 orelse #maxFeatures cfg > 1.0 then
           MlError.fail (MlError.InvalidConfig, "IForest maxFeatures must be in (0.0, 1.0]")
         else ())
      val () = checkContamination ("IForest contamination", #contamination cfg)
      val psi =
        case #maxSamples cfg of
          NONE => Int.min (256, n)
        | SOME m =>
            if m <= 0 then MlError.fail (MlError.InvalidConfig, "IForest maxSamples must be > 0")
            else Int.min (m, n)
      val dSub = Int.max (1, Real.round (#maxFeatures cfg * Real.fromInt p))
      val maxDepth = ceilLog2 psi
      val xCont = Tensor.contiguous x
      val xv = Tensor.toRealVector xCont

      fun buildForest (t : int, g : Random.gen, acc : itree list) : itree vector =
        if t >= nEst then Vector.fromList (List.rev acc)
        else
          let
            val (rIdxT, g1) = Tensor.randChoice {n = n, k = psi, replace = #bootstrap cfg, weights = NONE} g
            val rIdxs = Vector.fromList (List.map Int64.toInt (Tensor.toList rIdxT))
            val (fPool, g2) =
              if dSub >= p then (Vector.tabulate (p, fn j => j), g1)
              else
                let val (fT, g2') = Tensor.randChoice {n = p, k = dSub, replace = false, weights = NONE} g1
                in (Vector.fromList (List.map Int64.toInt (Tensor.toList fT)), g2') end
            val (tree, g3) = buildITree (xv, p, rIdxs, fPool, maxDepth, psi, g2)
          in
            buildForest (t + 1, g3, tree :: acc)
          end

      val trees = buildForest (0, Random.fromSeed (#seed cfg), [])
      val offset =
        case #contamination cfg of
          NONE => ~0.5
        | SOME c =>
            let val scores = scoreSamplesIForestCore (trees, psi, xv, n, p)
            in linearQuantile (scores, c) end
    in
      {trees = trees, maxSamples = psi, nFeatures = p, offset = offset}
    end

  fun scoreSamplesIForest (m : iforest_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkFeatureMatch (#nFeatures m, p, "scoreSamplesIForest")
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val scores = scoreSamplesIForestCore (#trees m, #maxSamples m, xv, n, p)
    in
      Tensor.fromRealVector ([n], scores)
    end

  fun decisionFunctionIForest (m : iforest_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val sc = scoreSamplesIForest m x
    in
      Tensor.sub (sc, Tensor.scalar TensorDtype.f64 (#offset m))
    end

  fun predictIForest (m : iforest_model) (x : Tensor.f64) : Tensor.i64 =
    let
      val df = decisionFunctionIForest m x
      val dfv = Tensor.toRealVector (Tensor.contiguous df)
      val n = RealVector.length dfv
    in
      Tensor.fromList TensorDtype.i64 ([n], List.tabulate (n, fn i =>
        if RealVector.sub (dfv, i) < 0.0 then Int64.fromInt (~1) else Int64.fromInt 1))
    end

  fun iforestTrees (m : iforest_model) =
    {trees = #trees m, maxSamples = #maxSamples m, nFeatures = #nFeatures m, offset = #offset m}

  fun fromIForestSpec ({trees, maxSamples, nFeatures, offset}
      : {trees : itree vector, maxSamples : int, nFeatures : int, offset : real}) : iforest_model =
    let
      val lim = MlError.defaultLimits
      val nTrees = Vector.length trees
      val () =
        if nTrees <= 0 then MlError.fail (MlError.InvalidInput, "fromIForestSpec: trees must be non-empty")
        else if nTrees > #maxTrees lim then MlError.fail (MlError.LimitExceeded, "fromIForestSpec: trees exceed maxTrees")
        else if nFeatures <= 0 orelse nFeatures > #maxFeatures lim then
          MlError.fail (MlError.InvalidInput, "fromIForestSpec: invalid nFeatures")
        else if maxSamples <= 0 orelse maxSamples > #maxSamples lim then
          MlError.fail (MlError.InvalidInput, "fromIForestSpec: invalid maxSamples")
        else checkFinite ("fromIForestSpec offset", offset)

      val totalNodes = ref 0
      fun validateTree (t : itree) : unit =
        let
          val nodes = #nodes t
          val nn = Vector.length nodes
          val () =
            if nn <= 0 then MlError.fail (MlError.InvalidFormat, "fromIForestSpec: empty tree")
            else if #maxSamples t <= 0 orelse #maxSamples t > #maxSamples lim then
              MlError.fail (MlError.InvalidFormat, "fromIForestSpec: invalid tree maxSamples")
            else (totalNodes := !totalNodes + nn;
                  if !totalNodes > #maxNodes lim then
                    MlError.fail (MlError.LimitExceeded, "fromIForestSpec: total nodes exceed maxNodes")
                  else ())
          val state = Array.array (nn, 0) (* 0=unvisited, 1=visiting, 2=done *)
          fun dfs (idx : int, depth : int) : unit =
            if idx < 0 orelse idx >= nn then
              MlError.fail (MlError.InvalidFormat, "fromIForestSpec: node index out of bounds")
            else if depth > #maxTreeDepth lim then
              MlError.fail (MlError.LimitExceeded, "fromIForestSpec: tree depth exceeds maxTreeDepth")
            else
              case Array.sub (state, idx) of
                1 => MlError.fail (MlError.InvalidFormat, "fromIForestSpec: cycle detected in tree")
              | 2 => MlError.fail (MlError.InvalidFormat, "fromIForestSpec: shared DAG node in tree")
              | _ =>
                  let
                    val nd = Vector.sub (nodes, idx)
                    val () = Array.update (state, idx, 1)
                    val () =
                      if #size nd < 0 then
                        MlError.fail (MlError.InvalidFormat, "fromIForestSpec: negative node size")
                      else if not (Real.isFinite (#splitVal nd)) then
                        MlError.fail (MlError.NonFiniteInput, "fromIForestSpec: non-finite splitVal")
                      else ()
                  in
                    if #feature nd = ~1 then
                      if #leftChild nd <> ~1 orelse #rightChild nd <> ~1 then
                        MlError.fail (MlError.InvalidFormat, "fromIForestSpec: leaf must have ~1 children")
                      else ()
                    else if #feature nd < 0 orelse #feature nd >= nFeatures then
                      MlError.fail (MlError.InvalidFormat, "fromIForestSpec: invalid split feature index")
                    else
                      (dfs (#leftChild nd, depth + 1);
                       dfs (#rightChild nd, depth + 1));
                    Array.update (state, idx, 2)
                  end
        in
          dfs (0, 0)
        end
      val () = Vector.app validateTree trees
    in
      {trees = trees, maxSamples = maxSamples, nFeatures = nFeatures, offset = offset}
    end

  (* ---- 2. Local Outlier Factor (LOF) ---- *)

  fun fitLof (cfg : lof_config) (x : Tensor.f64) : lof_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        if #nNeighbors cfg <= 0 then
          MlError.fail (MlError.InvalidConfig, "LOF nNeighbors must be > 0")
        else ()
      val () =
        if #leafSize cfg <= 0 then
          MlError.fail (MlError.InvalidConfig, "LOF leafSize must be > 0")
        else ()
      val () = checkContamination ("LOF contamination", #contamination cfg)
      val xCont = Tensor.contiguous x
      val idx = MlNeighbors.fitIndex {algo = #algo cfg, metric = #metric cfg, leafSize = #leafSize cfg}
                  (MlMatrix.Dense xCont)
    in
      if n <= 1 then
        let
          val negLof = Tensor.full TensorDtype.f64 ([n], ~1.0)
          val offset = case #contamination cfg of NONE => ~1.5 | SOME _ => ~1.0
        in
          {
            index = idx, nTrain = n, nFeatures = p, kEff = 1,
            kDist = RealVector.tabulate (n, fn _ => 0.0),
            lrd = RealVector.tabulate (n, fn _ => 1.0),
            negLof = negLof, offset = offset, novelty = #novelty cfg
          }
        end
      else
        let
          val kEff = Int.min (#nNeighbors cfg, n - 1)
          val kQ = kEff + 1
          val {distances, indices} = MlNeighbors.kneighbors idx {x = MlMatrix.Dense xCont, nNeighbors = kQ}
          val dv = Tensor.toRealVector (Tensor.contiguous distances)
          val iv = Vector.fromList (List.map Int64.toInt (Tensor.toList indices))

          (* Extract kEff neighbors per sample excluding self *)
          val nbrIdx = Array.array (n * kEff, 0)
          val nbrDist = RealArray.array (n * kEff, 0.0)
          val kDistArr = RealArray.array (n, 0.0)
          val () =
            let
              fun rowLp i =
                if i >= n then ()
                else
                  let
                    val srcOff = i * kQ
                    val dstOff = i * kEff
                    fun collect (j, written, skippedSelf) =
                      if written >= kEff then ()
                      else if j >= kQ then ()
                      else
                        let
                          val nb = Vector.sub (iv, srcOff + j)
                          val d = RealVector.sub (dv, srcOff + j)
                        in
                          if not skippedSelf andalso nb = i then
                            collect (j + 1, written, true)
                          else
                            (Array.update (nbrIdx, dstOff + written, nb);
                             RealArray.update (nbrDist, dstOff + written, d);
                             collect (j + 1, written + 1, skippedSelf))
                        end
                  in
                    collect (0, 0, false);
                    RealArray.update (kDistArr, i, RealArray.sub (nbrDist, dstOff + kEff - 1));
                    rowLp (i + 1)
                  end
            in
              rowLp 0
            end

          val kDistVec = RealArray.vector kDistArr
          val fk = Real.fromInt kEff
          val lrdVec = RealVector.tabulate (n, fn i =>
            let
              val off = i * kEff
              fun sumReach (t, acc) =
                if t >= kEff then acc
                else
                  let
                    val nb = Array.sub (nbrIdx, off + t)
                    val d = RealArray.sub (nbrDist, off + t)
                    val rDist = Real.max (RealVector.sub (kDistVec, nb), d)
                  in
                    sumReach (t + 1, acc + rDist)
                  end
              val meanReach = sumReach (0, 0.0) / fk
            in
              1.0 / Real.max (meanReach, 1.0e~12)
            end)

          val negLofVec = RealVector.tabulate (n, fn i =>
            let
              val off = i * kEff
              val lrdI = RealVector.sub (lrdVec, i)
              fun sumRatio (t, acc) =
                if t >= kEff then acc
                else
                  let
                    val nb = Array.sub (nbrIdx, off + t)
                    val lrdNb = RealVector.sub (lrdVec, nb)
                    val ratio =
                      if lrdI <= 0.0 then (if lrdNb <= 0.0 then 1.0 else 1.0e12)
                      else
                        let val r = lrdNb / lrdI
                        in if Real.isFinite r then r else 1.0e12 end
                  in sumRatio (t + 1, acc + ratio) end
            in
              ~ (sumRatio (0, 0.0) / fk)
            end)

          val offset =
            case #contamination cfg of
              NONE => ~1.5
            | SOME c => linearQuantile (negLofVec, c)
        in
          {
            index = idx,
            nTrain = n,
            nFeatures = p,
            kEff = kEff,
            kDist = kDistVec,
            lrd = lrdVec,
            negLof = Tensor.fromRealVector ([n], negLofVec),
            offset = offset,
            novelty = #novelty cfg
          }
        end
    end

  fun fitPredictLof (cfg : lof_config) (x : Tensor.f64) : Tensor.i64 =
    let
      val m = fitLof cfg x
      val nlv = Tensor.toRealVector (Tensor.contiguous (#negLof m))
      val n = RealVector.length nlv
      val off = #offset m
    in
      Tensor.fromList TensorDtype.i64 ([n], List.tabulate (n, fn i =>
        if RealVector.sub (nlv, i) < off then Int64.fromInt (~1) else Int64.fromInt 1))
    end

  fun scoreSamplesLof (m : lof_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val () =
        if not (#novelty m) then
          MlError.fail (MlError.UnsupportedOperation,
            "scoreSamplesLof requires novelty = true in lof_config")
        else ()
      val (nq, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkFeatureMatch (#nFeatures m, p, "scoreSamplesLof")
    in
      if #nTrain m <= 1 then Tensor.full TensorDtype.f64 ([nq], ~1.0)
      else
        let
          val kEff = #kEff m
          val fk = Real.fromInt kEff
          val {distances, indices} =
            MlNeighbors.kneighbors (#index m) {x = MlMatrix.Dense (Tensor.contiguous x), nNeighbors = kEff}
          val dv = Tensor.toRealVector (Tensor.contiguous distances)
          val iv = Vector.fromList (List.map Int64.toInt (Tensor.toList indices))
          val kDistVec = #kDist m
          val lrdTrain = #lrd m
          val scores = RealVector.tabulate (nq, fn i =>
            let
              val off = i * kEff
              fun sumReach (t, acc) =
                if t >= kEff then acc
                else
                  let
                    val nb = Vector.sub (iv, off + t)
                    val d = RealVector.sub (dv, off + t)
                  in
                    sumReach (t + 1, acc + Real.max (RealVector.sub (kDistVec, nb), d))
                  end
              val lrdQ = 1.0 / Real.max (sumReach (0, 0.0) / fk, 1.0e~12)
              fun sumRatio (t, acc) =
                if t >= kEff then acc
                else
                  let
                    val lrdNb = RealVector.sub (lrdTrain, Vector.sub (iv, off + t))
                    val ratio =
                      if lrdQ <= 0.0 then (if lrdNb <= 0.0 then 1.0 else 1.0e12)
                      else
                        let val r = lrdNb / lrdQ
                        in if Real.isFinite r then r else 1.0e12 end
                  in sumRatio (t + 1, acc + ratio) end
            in
              ~ (sumRatio (0, 0.0) / fk)
            end)
        in
          Tensor.fromRealVector ([nq], scores)
        end
    end

  fun decisionFunctionLof (m : lof_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val () =
        if not (#novelty m) then
          MlError.fail (MlError.UnsupportedOperation,
            "decisionFunctionLof requires novelty = true in lof_config")
        else ()
      val sc = scoreSamplesLof m x
    in
      Tensor.sub (sc, Tensor.scalar TensorDtype.f64 (#offset m))
    end

  fun predictLof (m : lof_model) (x : Tensor.f64) : Tensor.i64 =
    let
      val () =
        if not (#novelty m) then
          MlError.fail (MlError.UnsupportedOperation,
            "predictLof requires novelty = true in lof_config")
        else ()
      val df = decisionFunctionLof m x
      val dfv = Tensor.toRealVector (Tensor.contiguous df)
      val n = RealVector.length dfv
    in
      Tensor.fromList TensorDtype.i64 ([n], List.tabulate (n, fn i =>
        if RealVector.sub (dfv, i) < 0.0 then Int64.fromInt (~1) else Int64.fromInt 1))
    end

  fun negativeOutlierFactor (m : lof_model) : Tensor.f64 = #negLof m

  (* ---- 3. Elliptic Envelope (FastMCD) ---- *)

  fun subsetMeanAndCov (xv : RealVector.vector, p : int, idxs : int list, assumeCentered : bool)
      : RealVector.vector * Tensor.f64 =
    let
      val h = List.length idxs
      val fh = Real.fromInt h
      val muArr = RealArray.array (p, 0.0)
      val () =
        if assumeCentered then ()
        else
          (List.app (fn r =>
             let val off = r * p
                 fun lpC c = if c >= p then () else (RealArray.update (muArr, c, RealArray.sub (muArr, c) + RealVector.sub (xv, off + c)); lpC (c + 1))
             in lpC 0 end) idxs;
           let fun divC c = if c >= p then () else (RealArray.update (muArr, c, RealArray.sub (muArr, c) / fh); divC (c + 1))
           in divC 0 end)
      val covArr = RealArray.array (p * p, 0.0)
      val () =
        List.app (fn r =>
          let
            val off = r * p
            fun lpC1 c1 =
              if c1 >= p then ()
              else
                let
                  val d1 = RealVector.sub (xv, off + c1) - RealArray.sub (muArr, c1)
                  fun lpC2 c2 =
                    if c2 >= p then ()
                    else
                      let val d2 = RealVector.sub (xv, off + c2) - RealArray.sub (muArr, c2)
                      in
                        RealArray.update (covArr, c1 * p + c2, RealArray.sub (covArr, c1 * p + c2) + d1 * d2);
                        lpC2 (c2 + 1)
                      end
                in lpC2 0; lpC1 (c1 + 1) end
          in lpC1 0 end) idxs
      val () =
        let
          fun lp i = if i >= p * p then () else (RealArray.update (covArr, i, RealArray.sub (covArr, i) / fh); lp (i + 1))
        in lp 0 end
    in
      (RealArray.vector muArr, Tensor.fromRealVector ([p, p], RealArray.vector covArr))
    end

  fun cholLogDetAndInvL (cov : Tensor.f64, p : int) : (real * Tensor.f64) option =
    let
      val cholL = Lapack.cholesky {uplo = Lapack.Lower} cov
      val lv = Tensor.toRealVector (Tensor.contiguous cholL)
      fun sumLog (i, acc) =
        if i >= p then SOME acc
        else
          let val d = RealVector.sub (lv, i * p + i)
          in if not (Real.isFinite d) orelse d <= 0.0 then NONE else sumLog (i + 1, acc + Math.ln d) end
    in
      case sumLog (0, 0.0) of
        NONE => NONE
      | SOME s =>
          let
            val eyeP = Tensor.identity TensorDtype.f64 p
            val invL = Tensor.contiguous (Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (cholL, eyeP))
            val iv = Tensor.toRealVector invL
            val len = RealVector.length iv
            fun allFin i =
              if i >= len then true
              else Real.isFinite (RealVector.sub (iv, i)) andalso allFin (i + 1)
          in
            if Real.isFinite s andalso allFin 0 then SOME (2.0 * s, invL)
            else NONE
          end
    end
    handle TensorError.TensorError _ => NONE

  fun mahalanobisFromInvL (xv : RealVector.vector, n : int, p : int,
                           mu : RealVector.vector, invL : Tensor.f64) : RealVector.vector =
    let
      val iv = Tensor.toRealVector (Tensor.contiguous invL)
      val diffArr = RealArray.array (p, 0.0)
    in
      RealVector.tabulate (n, fn i =>
        let
          val xOff = i * p
          fun mkDiff c = if c >= p then () else (RealArray.update (diffArr, c, RealVector.sub (xv, xOff + c) - RealVector.sub (mu, c)); mkDiff (c + 1))
          val () = mkDiff 0
          (* L^-1 * (x - mu): row r uses columns c <= r *)
          fun quad (r, acc) =
            if r >= p then acc
            else
              let
                val rOff = r * p
                fun dot (c, s) =
                  if c > r then s
                  else dot (c + 1, s + RealVector.sub (iv, rOff + c) * RealArray.sub (diffArr, c))
                val z = dot (0, 0.0)
              in
                quad (r + 1, acc + z * z)
              end
        in
          quad (0, 0.0)
        end)
    end

  fun sortIdxByScoreAsc (scores : RealVector.vector) : int list =
    let
      val n = RealVector.length scores
      val pairs = List.tabulate (n, fn i => (i, RealVector.sub (scores, i)))
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge ((x as (i1, d1)) :: xs, (y as (i2, d2)) :: ys) =
            if d1 < d2 orelse (Real.== (d1, d2) andalso i1 <= i2) then x :: merge (xs, y :: ys)
            else y :: merge (x :: xs, ys)
      fun ms [] = []
        | ms [x] = [x]
        | ms ls = let val h = List.length ls div 2 in merge (ms (List.take (ls, h)), ms (List.drop (ls, h))) end
    in
      List.map #1 (ms pairs)
    end

  fun fitEllipticEnvelope (cfg : elliptic_envelope_config) (x : Tensor.f64) : elliptic_envelope_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        (checkFinite ("EllipticEnvelope contamination", #contamination cfg);
         if #contamination cfg <= 0.0 orelse #contamination cfg > 0.5 then
           MlError.fail (MlError.InvalidConfig, "EllipticEnvelope contamination must be in (0.0, 0.5]")
         else ())
      val () =
        case #supportFraction cfg of
          NONE => ()
        | SOME sf =>
            (checkFinite ("EllipticEnvelope supportFraction", sf);
             if sf <= 0.5 orelse sf > 1.0 then
               MlError.fail (MlError.InvalidConfig, "EllipticEnvelope supportFraction must be in (0.5, 1.0]")
             else ())
      val () =
        if n <= p then
          MlError.fail (MlError.InvalidInput,
            "EllipticEnvelope requires nSamples (" ^ Int.toString n ^ ") > nFeatures (" ^ Int.toString p ^ ")")
        else ()
      val xCont = Tensor.contiguous x
      val xv = Tensor.toRealVector xCont
      val h =
        case #supportFraction cfg of
          NONE => Int.min (n, Int.max (p + 1, (n + p + 1) div 2))
        | SOME sf => Int.min (n, Int.max (p + 1, Real.floor (sf * Real.fromInt n)))

      fun cStep (mu : RealVector.vector, invL : Tensor.f64) =
        let
          val d2 = mahalanobisFromInvL (xv, n, p, mu, invL)
          val ord = sortIdxByScoreAsc d2
          val hIdxs = List.take (ord, h)
          val (muNew, covNew) = subsetMeanAndCov (xv, p, hIdxs, #assumeCentered cfg)
        in
          case cholLogDetAndInvL (covNew, p) of
            NONE => NONE
          | SOME (ldNew, invLNew) => SOME (muNew, covNew, ldNew, invLNew, hIdxs)
        end

      fun runCSteps (mu : RealVector.vector, cov : Tensor.f64, ld : real, invL : Tensor.f64,
                     maxSteps : int) =
        let
          fun lp (step, m, c, l, il) =
            if step >= maxSteps then (m, c, l, il)
            else
              case cStep (m, il) of
                NONE => (m, c, l, il)
              | SOME (m1, c1, l1, il1, _) =>
                  if l - l1 <= 1.0e~12 * (1.0 + Real.abs l) then (m1, c1, l1, il1)
                  else lp (step + 1, m1, c1, l1, il1)
        in
          lp (0, mu, cov, ld, invL)
        end

      (* Generate deterministic trial subsets of size p + 1 *)
      val nTrials = 20
      fun evalTrials (t : int, g : Random.gen, bestOpt : (RealVector.vector * Tensor.f64 * real * Tensor.f64) option) =
        if t >= nTrials then bestOpt
        else
          let
            val (idxT, g') = Tensor.randChoice {n = n, k = p + 1, replace = false, weights = NONE} g
            val baseIdxs = List.map Int64.toInt (Tensor.toList idxT)
            val (mu0, cov0) = subsetMeanAndCov (xv, p, baseIdxs, #assumeCentered cfg)
          in
            case cholLogDetAndInvL (cov0, p) of
              NONE => evalTrials (t + 1, g', bestOpt)
            | SOME (ld0, invL0) =>
                let
                  val cand as (_, _, ld1, _) = runCSteps (mu0, cov0, ld0, invL0, 4)
                  val bestNext =
                    case bestOpt of
                      NONE => SOME cand
                    | SOME (b as (_, _, bLd, _)) => if ld1 < bLd then SOME cand else SOME b
                in
                  evalTrials (t + 1, g', bestNext)
                end
          end

      val bestInit =
        case evalTrials (0, Random.fromSeed (#seed cfg), NONE) of
          SOME b => b
        | NONE =>
            let
              val allIdxs = List.tabulate (n, fn i => i)
              val (muAll, covAll) = subsetMeanAndCov (xv, p, allIdxs, #assumeCentered cfg)
            in
              case cholLogDetAndInvL (covAll, p) of
                NONE => MlError.fail (MlError.SingularCovariance, "EllipticEnvelope: sample covariance is singular")
              | SOME (ldAll, invLAll) => (muAll, covAll, ldAll, invLAll)
            end

      val (muRaw, covRaw, _, invLRaw) = runCSteps (#1 bestInit, #2 bestInit, #3 bestInit, #4 bestInit, 25)
      val d2Raw = mahalanobisFromInvL (xv, n, p, muRaw, invLRaw)
      val medD2 = linearQuantile (d2Raw, 0.5)
      val chi2Med = Dist.quantile (Dist.ChiSquare {df = Real.fromInt p}) 0.5
      val cFactor = if chi2Med > 0.0 andalso medD2 > 0.0 then medD2 / chi2Med else 1.0
      val covCons = Tensor.mul (covRaw, Tensor.scalar TensorDtype.f64 cFactor)

      (* One-step reweighting using chi^2_{p, 0.975} *)
      val chi2Cut = Dist.quantile (Dist.ChiSquare {df = Real.fromInt p}) 0.975
      val d2Corr = RealVector.map (fn v => v / cFactor) d2Raw
      val supportArr = Array.array (n, false)
      val rewIdxsRev = ref ([] : int list)
      val () =
        let
          fun lp i =
            if i >= n then ()
            else
              (if RealVector.sub (d2Corr, i) <= chi2Cut then
                 (Array.update (supportArr, i, true); rewIdxsRev := i :: !rewIdxsRev)
               else ();
               lp (i + 1))
        in lp 0 end
      val rewIdxs =
        if List.length (!rewIdxsRev) >= p + 1 then List.rev (!rewIdxsRev)
        else
          let
            val ord = sortIdxByScoreAsc d2Corr
            val topH = List.take (ord, h)
            val () = Array.modify (fn _ => false) supportArr
            val () = List.app (fn idx => Array.update (supportArr, idx, true)) topH
          in
            topH
          end

      val (muFinal0, covFinal0) = subsetMeanAndCov (xv, p, rewIdxs, #assumeCentered cfg)
      val (muFinal, covFinal, invLFinal) =
        case cholLogDetAndInvL (covFinal0, p) of
          SOME (_, il) => (muFinal0, covFinal0, il)
        | NONE =>
            case cholLogDetAndInvL (covCons, p) of
              SOME (_, il) => (muRaw, covCons, il)
            | NONE => MlError.fail (MlError.SingularCovariance, "EllipticEnvelope: reweighted covariance is singular")

      (* Precision = Sigma^-1 = L^{-T} L^{-1} *)
      val precMat = Tensor.contiguous (Blas.gemm {
        transA = Blas.Trans, transB = Blas.NoTrans,
        alpha = 1.0, a = invLFinal, b = invLFinal, beta = 0.0, c = NONE
      })
      val d2Final = mahalanobisFromInvL (xv, n, p, muFinal, invLFinal)
      val thresh = linearQuantile (d2Final, 1.0 - #contamination cfg)
      val offset = ~thresh
      val supportMask = Tensor.fromList TensorDtype.bool ([n], List.tabulate (n, fn i => Array.sub (supportArr, i)))
    in
      {
        location = Tensor.fromRealVector ([p], muFinal),
        covariance = covFinal,
        precision = precMat,
        offset = offset,
        support = supportMask,
        nFeatures = p
      }
    end

  fun mahalanobisEllipticEnvelope (m : elliptic_envelope_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkFeatureMatch (#nFeatures m, p, "mahalanobisEllipticEnvelope")
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val mv = Tensor.toRealVector (Tensor.contiguous (#location m))
      val pv = Tensor.toRealVector (Tensor.contiguous (#precision m))
      val diffArr = RealArray.array (p, 0.0)
      val d2 = RealVector.tabulate (n, fn i =>
        let
          val xOff = i * p
          fun mkDiff c = if c >= p then () else (RealArray.update (diffArr, c, RealVector.sub (xv, xOff + c) - RealVector.sub (mv, c)); mkDiff (c + 1))
          val () = mkDiff 0
          fun lpR (r, acc) =
            if r >= p then Real.max (0.0, acc)
            else
              let
                val dr = RealArray.sub (diffArr, r)
                val pOff = r * p
                fun lpC (c, s) =
                  if c >= p then s
                  else lpC (c + 1, s + RealVector.sub (pv, pOff + c) * RealArray.sub (diffArr, c))
              in
                lpR (r + 1, acc + dr * lpC (0, 0.0))
              end
        in
          lpR (0, 0.0)
        end)
    in
      Tensor.fromRealVector ([n], d2)
    end

  fun scoreSamplesEllipticEnvelope (m : elliptic_envelope_model) (x : Tensor.f64) : Tensor.f64 =
    Tensor.neg (mahalanobisEllipticEnvelope m x)

  fun decisionFunctionEllipticEnvelope (m : elliptic_envelope_model) (x : Tensor.f64) : Tensor.f64 =
    Tensor.sub (scoreSamplesEllipticEnvelope m x, Tensor.scalar TensorDtype.f64 (#offset m))

  fun predictEllipticEnvelope (m : elliptic_envelope_model) (x : Tensor.f64) : Tensor.i64 =
    let
      val df = decisionFunctionEllipticEnvelope m x
      val dfv = Tensor.toRealVector (Tensor.contiguous df)
      val n = RealVector.length dfv
    in
      Tensor.fromList TensorDtype.i64 ([n], List.tabulate (n, fn i =>
        if RealVector.sub (dfv, i) < 0.0 then Int64.fromInt (~1) else Int64.fromInt 1))
    end

  fun ellipticEnvelopeParams (m : elliptic_envelope_model) =
    {
      location = #location m,
      covariance = #covariance m,
      precision = #precision m,
      offset = #offset m,
      support = #support m
    }

  fun fromEllipticEnvelopeSpec ({location, covariance, precision, offset, support}
      : {location : Tensor.f64, covariance : Tensor.f64, precision : Tensor.f64, offset : real, support : Tensor.mask})
      : elliptic_envelope_model =
    let
      val p =
        case Tensor.shape location of
          [d] => if d <= 0 then MlError.fail (MlError.InvalidInput, "fromEllipticEnvelopeSpec: empty location") else d
        | _ => MlError.fail (MlError.ShapeMismatch, "fromEllipticEnvelopeSpec: location must be 1-D")
      val () =
        if p > #maxFeatures MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "fromEllipticEnvelopeSpec: feature count exceeds maxFeatures")
        else ()
      val (cr, cc) = MlMatrix.validateDense2d {allowNaN = false} covariance
      val (pr, pc) = MlMatrix.validateDense2d {allowNaN = false} precision
      val () =
        if cr <> p orelse cc <> p orelse pr <> p orelse pc <> p then
          MlError.fail (MlError.ShapeMismatch, "fromEllipticEnvelopeSpec: covariance/precision shape mismatch")
        else ()
      val locV = Tensor.toRealVector (Tensor.contiguous location)
      val () =
        let fun lp i = if i >= p then () else (checkFinite ("fromEllipticEnvelopeSpec location", RealVector.sub (locV, i)); lp (i + 1))
        in lp 0 end
      val () = checkFinite ("fromEllipticEnvelopeSpec offset", offset)
      val () =
        case Tensor.shape support of
          [ns] => if ns <= 0 then MlError.fail (MlError.EmptyData, "fromEllipticEnvelopeSpec: support is empty") else ()
        | _ => MlError.fail (MlError.ShapeMismatch, "fromEllipticEnvelopeSpec: support must be 1-D")
      fun checkSym (what : string, mat : Tensor.f64) : unit =
        let
          val mv = Tensor.toRealVector (Tensor.contiguous mat)
          fun lpI i =
            if i >= p then ()
            else
              let
                fun lpJ j =
                  if j >= p then ()
                  else
                    let
                      val aij = RealVector.sub (mv, i * p + j)
                      val aji = RealVector.sub (mv, j * p + i)
                      val tol = 1.0e~8 * (1.0 + Real.max (Real.abs aij, Real.abs aji))
                    in
                      if Real.abs (aij - aji) > tol then
                        MlError.fail (MlError.SingularCovariance,
                          "fromEllipticEnvelopeSpec: " ^ what ^ " is not symmetric")
                      else lpJ (j + 1)
                    end
              in
                lpJ (i + 1);
                lpI (i + 1)
              end
        in
          lpI 0
        end
      val () = checkSym ("covariance", covariance)
      val () = checkSym ("precision", precision)
      val () =
        case cholLogDetAndInvL (covariance, p) of
          NONE => MlError.fail (MlError.SingularCovariance, "fromEllipticEnvelopeSpec: covariance is not positive definite")
        | SOME _ => ()
      val () =
        case cholLogDetAndInvL (precision, p) of
          NONE => MlError.fail (MlError.SingularCovariance, "fromEllipticEnvelopeSpec: precision is not positive definite")
        | SOME _ => ()
    in
      {
        location = Tensor.contiguous location,
        covariance = Tensor.contiguous covariance,
        precision = Tensor.contiguous precision,
        offset = offset,
        support = Tensor.contiguous support,
        nFeatures = p
      }
    end

  (* ---- 4. First-Class `MlPipe` Anomaly Adapters ---- *)

  fun asIForest (cfg : iforest_config) : MlPipe.anomaly_spec = {
    name = "IsolationForest",
    fit = fn x =>
      let val m = fitIForest cfg x
      in {name = "IsolationForest", decisionFunction = decisionFunctionIForest m, predict = predictIForest m} end
  }

  fun asLof (cfg : lof_config) : MlPipe.anomaly_spec = {
    name = "LocalOutlierFactor",
    fit = fn x =>
      let
        val cfgNov : lof_config = {
          nNeighbors = #nNeighbors cfg,
          algo = #algo cfg,
          metric = #metric cfg,
          leafSize = #leafSize cfg,
          contamination = #contamination cfg,
          novelty = true
        }
        val m = fitLof cfgNov x
      in
        {name = "LocalOutlierFactor", decisionFunction = decisionFunctionLof m, predict = predictLof m}
      end
  }

  fun asEllipticEnvelope (cfg : elliptic_envelope_config) : MlPipe.anomaly_spec = {
    name = "EllipticEnvelope",
    fit = fn x =>
      let val m = fitEllipticEnvelope cfg x
      in {name = "EllipticEnvelope", decisionFunction = decisionFunctionEllipticEnvelope m, predict = predictEllipticEnvelope m} end
  }

  fun asOneClassSvm (cfg : {nu : real, kernel : MlSvm.kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real})
      : MlPipe.anomaly_spec =
    MlSvm.asOneClassSvm cfg
end
