(* Unsupervised clustering algorithms: Lloyd/Elkan/MiniBatch K-Means, FasterPAM
   K-Medoids, DBSCAN, OPTICS, HDBSCAN, NN-chain Agglomerative, GMM, Variational
   Bayesian GMM, Spectral, MeanShift, AffinityPropagation, and BIRCH.

   Implements: ML_CLUSTER *)
structure MlCluster :> ML_CLUSTER =
struct
  datatype kmeans_init = KMeansPlusPlus | RandomInit
  datatype kmeans_algo = Lloyd | Elkan
  datatype kmedoids_init = KMedoidsPlusPlus | BuildInit | RandomMedoids
  datatype hdbscan_select = EomSelect | LeafSelect
  datatype linkage_method = SingleLinkage | CompleteLinkage | AverageLinkage | WardLinkage
  datatype cov_type = FullCov | TiedCov | DiagCov | SphericalCov
  datatype spectral_affinity = RbfAffinity of real | NearestNeighborsAffinity of int

  type kmeans_config = {
    nClusters : int,
    init : kmeans_init,
    algo : kmeans_algo,
    nInit : int,
    maxIter : int,
    tol : real,
    seed : Word64.word
  }

  type minibatch_config = {
    nClusters : int,
    batchSize : int,
    maxIter : int,
    tol : real,
    maxNoImprovement : int,
    reassignmentRatio : real,
    seed : Word64.word
  }

  type kmedoids_config = {
    nClusters : int,
    metric : Tensor.dist_metric,
    init : kmedoids_init,
    maxIter : int,
    seed : Word64.word
  }

  type dbscan_config = {
    eps : real,
    minSamples : int,
    metric : MlNeighbors.distance_metric,
    algo : MlNeighbors.neighbor_algo,
    leafSize : int
  }

  type optics_config = {
    minSamples : int,
    maxEps : real option,
    metric : MlNeighbors.distance_metric,
    xi : real,
    minClusterSize : int option
  }

  type hdbscan_config = {
    minClusterSize : int,
    minSamples : int option,
    metric : MlNeighbors.distance_metric,
    clusterSelection : hdbscan_select,
    clusterSelectionEpsilon : real,
    allowSingleCluster : bool
  }

  type condensed_node = {
    parent : int,
    child : int,
    lambdaVal : real,
    childSize : int
  }

  type agglomerative_config = {
    nClusters : int option,
    distanceThreshold : real option,
    linkage : linkage_method,
    metric : Tensor.dist_metric
  }

  type gmm_config = {
    nComponents : int,
    covType : cov_type,
    regCovar : real,
    tol : real,
    maxIter : int,
    nInit : int,
    seed : Word64.word
  }

  type bgmm_config = {
    nComponents : int,
    covType : cov_type,
    weightConcentrationPrior : real option,
    regCovar : real,
    tol : real,
    maxIter : int,
    nInit : int,
    seed : Word64.word
  }

  type spectral_config = {
    nClusters : int,
    affinity : spectral_affinity,
    nInit : int,
    seed : Word64.word
  }

  type meanshift_config = {
    bandwidth : real option,
    binSeeding : bool,
    minBinFreq : int,
    clusterAll : bool,
    maxIter : int
  }

  type affinity_prop_config = {
    damping : real,
    maxIter : int,
    convergenceIter : int,
    preference : real option
  }

  type birch_config = {
    threshold : real,
    branchingFactor : int,
    nClusters : int option
  }

  type kmeans_model = {
    centers : Tensor.f64,
    labels : Tensor.i64,
    inertia : real,
    nIter : int,
    nFeatures : int,
    counts : RealVector.vector
  }

  type kmedoids_model = {
    medoidIndices : Tensor.i64,
    medoids : Tensor.f64,
    labels : Tensor.i64,
    inertia : real,
    nIter : int,
    metric : Tensor.dist_metric,
    nFeatures : int
  }

  type dbscan_result = {
    labels : Tensor.i64,
    coreIndices : Tensor.i64,
    components : Tensor.f64
  }

  type optics_result = {
    labels : Tensor.i64,
    reachability : Tensor.f64,
    ordering : Tensor.i64,
    coreDistances : Tensor.f64,
    predecessor : Tensor.i64
  }

  type hdbscan_model = {
    labels : Tensor.i64,
    probabilities : Tensor.f64,
    outlierScores : Tensor.f64,
    condensedTree : condensed_node vector,
    singleLinkage : Tensor.f64
  }

  type agglomerative_model = {
    labels : Tensor.i64,
    linkage : Tensor.f64
  }

  type gmm_model = {
    weights : Tensor.f64,
    means : Tensor.f64,
    covariances : Tensor.f64,
    covType : cov_type,
    precChol : Tensor.f64,
    logDetChol : RealVector.vector,
    converged : bool,
    nIter : int,
    lowerBound : real,
    nFeatures : int
  }

  type bgmm_model = {
    weights : Tensor.f64,
    means : Tensor.f64,
    covariances : Tensor.f64,
    covType : cov_type,
    weightConcentration : Tensor.f64,
    precChol : Tensor.f64,
    logDetChol : RealVector.vector,
    logPiTilde : RealVector.vector,
    logLambdaTilde : RealVector.vector,
    nu : RealVector.vector,
    beta : RealVector.vector,
    converged : bool,
    nIter : int,
    lowerBound : real,
    nFeatures : int
  }

  type spectral_result = {
    labels : Tensor.i64,
    affinityMatrix : SparseMat.f64
  }

  type meanshift_model = {
    clusterCenters : Tensor.f64,
    labels : Tensor.i64,
    nIter : int,
    bandwidth : real,
    clusterAll : bool,
    nFeatures : int
  }

  type affinity_prop_model = {
    clusterCentersIndices : Tensor.i64,
    clusterCenters : Tensor.f64,
    labels : Tensor.i64,
    nIter : int,
    nFeatures : int
  }

  type birch_model = {
    subclusterCenters : Tensor.f64,
    subclusterLabels : Tensor.i64,
    labels : Tensor.i64,
    nFeatures : int
  }

  val defaultKMeansConfig : kmeans_config = {
    nClusters = 8,
    init = KMeansPlusPlus,
    algo = Elkan,
    nInit = 10,
    maxIter = 300,
    tol = 1.0e~4,
    seed = 0w42
  }

  val defaultMiniBatchConfig : minibatch_config = {
    nClusters = 8,
    batchSize = 256,
    maxIter = 100,
    tol = 0.0,
    maxNoImprovement = 10,
    reassignmentRatio = 0.01,
    seed = 0w42
  }

  val defaultKMedoidsConfig : kmedoids_config = {
    nClusters = 8,
    metric = Tensor.DistEuclidean,
    init = KMedoidsPlusPlus,
    maxIter = 300,
    seed = 0w42
  }

  val defaultDbscanConfig : dbscan_config = {
    eps = 0.5,
    minSamples = 5,
    metric = MlNeighbors.MetricEuclidean,
    algo = MlNeighbors.AutoAlgo,
    leafSize = 30
  }

  val defaultOpticsConfig : optics_config = {
    minSamples = 5,
    maxEps = NONE,
    metric = MlNeighbors.MetricEuclidean,
    xi = 0.05,
    minClusterSize = NONE
  }

  val defaultHdbscanConfig : hdbscan_config = {
    minClusterSize = 5,
    minSamples = NONE,
    metric = MlNeighbors.MetricEuclidean,
    clusterSelection = EomSelect,
    clusterSelectionEpsilon = 0.0,
    allowSingleCluster = false
  }

  val defaultAgglomerativeConfig : agglomerative_config = {
    nClusters = SOME 2,
    distanceThreshold = NONE,
    linkage = WardLinkage,
    metric = Tensor.DistEuclidean
  }

  val defaultGmmConfig : gmm_config = {
    nComponents = 1,
    covType = FullCov,
    regCovar = 1.0e~6,
    tol = 1.0e~3,
    maxIter = 100,
    nInit = 1,
    seed = 0w42
  }

  val defaultBgmmConfig : bgmm_config = {
    nComponents = 1,
    covType = FullCov,
    weightConcentrationPrior = NONE,
    regCovar = 1.0e~6,
    tol = 1.0e~3,
    maxIter = 100,
    nInit = 1,
    seed = 0w42
  }

  val defaultSpectralConfig : spectral_config = {
    nClusters = 8,
    affinity = RbfAffinity 1.0,
    nInit = 10,
    seed = 0w42
  }

  val defaultMeanShiftConfig : meanshift_config = {
    bandwidth = NONE,
    binSeeding = false,
    minBinFreq = 1,
    clusterAll = true,
    maxIter = 300
  }

  val defaultAffinityPropConfig : affinity_prop_config = {
    damping = 0.5,
    maxIter = 200,
    convergenceIter = 15,
    preference = NONE
  }

  val defaultBirchConfig : birch_config = {
    threshold = 0.5,
    branchingFactor = 50,
    nClusters = SOME 3
  }

  (* ---- Shared Validation & Numeric Helpers ---- *)

  val piConst : real = 3.14159265358979323846
  val log2Pi : real = Math.ln (2.0 * piConst)

  fun checkFiniteReal (what : string, v : real) : unit =
    if not (Real.isFinite v) then
      MlError.fail (MlError.NonFiniteInput, what ^ " must be finite")
    else ()

  fun checkPosReal (what : string, v : real) : unit =
    (checkFiniteReal (what, v);
     if v <= 0.0 then
       MlError.fail (MlError.InvalidConfig, what ^ " must be > 0.0")
     else ())

  fun checkNonNegReal (what : string, v : real) : unit =
    (checkFiniteReal (what, v);
     if v < 0.0 then
       MlError.fail (MlError.InvalidConfig, what ^ " must be >= 0.0")
     else ())

  fun checkPosInt (what : string, v : int) : unit =
    if v <= 0 then
      MlError.fail (MlError.InvalidConfig, what ^ " must be > 0")
    else ()

  fun checkClusterLimit (what : string, k : int) : unit =
    (checkPosInt (what, k);
     if k > #maxClusters MlError.defaultLimits then
       MlError.fail (MlError.LimitExceeded, what ^ " exceeds maxClusters")
     else ())

  fun checkIterLimit (what : string, m : int) : unit =
    (checkPosInt (what, m);
     if m > #maxIter MlError.defaultLimits then
       MlError.fail (MlError.LimitExceeded, what ^ " exceeds maxIter")
     else ())

  fun checkFeatureMatch (expected : int, actual : int, whereStr : string) : unit =
    if expected <> actual then
      MlError.fail (MlError.ShapeMismatch,
        whereStr ^ ": expected " ^ Int.toString expected ^
        " features, got " ^ Int.toString actual)
    else ()

  fun validateDistMetric (m : Tensor.dist_metric) : unit =
    case m of
      Tensor.DistMinkowski p =>
        (checkFiniteReal ("Minkowski p", p);
         if p <= 0.0 then
           MlError.fail (MlError.InvalidConfig, "Minkowski p must be > 0")
         else ())
    | _ => ()

  fun sqDistRow (xv : RealVector.vector, xOff : int, yv : RealVector.vector, yOff : int, p : int) : real =
    let
      fun lp (c, acc) =
        if c >= p then acc
        else
          let val d = RealVector.sub (xv, xOff + c) - RealVector.sub (yv, yOff + c)
          in lp (c + 1, acc + d * d) end
    in
      lp (0, 0.0)
    end

  fun sqDistRowArr (xv : RealVector.vector, xOff : int, yArr : RealArray.array, yOff : int, p : int) : real =
    let
      fun lp (c, acc) =
        if c >= p then acc
        else
          let val d = RealVector.sub (xv, xOff + c) - RealArray.sub (yArr, yOff + c)
          in lp (c + 1, acc + d * d) end
    in
      lp (0, 0.0)
    end

  fun checkQuadraticLimit (what : string, n : int, bytesPerPair : int) : unit =
    let
      val nn = IntInf.* (IntInf.fromInt n, IntInf.fromInt n)
      val need = IntInf.* (nn, IntInf.fromInt bytesPerPair)
    in
      if IntInf.> (need, #maxBytes MlError.defaultLimits) then
        MlError.fail (MlError.LimitExceeded,
          what ^ ": O(n^2) working set for n=" ^ Int.toString n ^ " exceeds maxBytes")
      else ()
    end

  fun maxAbsRv (rv : RealVector.vector) : real =
    let
      val len = RealVector.length rv
      fun lp (i, mx) =
        if i >= len then mx
        else lp (i + 1, Real.max (mx, Real.abs (RealVector.sub (rv, i))))
    in
      lp (0, 0.0)
    end

  fun sqDistArrArr (aArr : RealArray.array, aOff : int, bArr : RealArray.array, bOff : int, p : int) : real =
    let
      fun lp (c, acc) =
        if c >= p then acc
        else
          let val d = RealArray.sub (aArr, aOff + c) - RealArray.sub (bArr, bOff + c)
          in lp (c + 1, acc + d * d) end
    in
      lp (0, 0.0)
    end

  fun l2DistRow (xv : RealVector.vector, xOff : int, yv : RealVector.vector, yOff : int, p : int) : real =
    let
      val sq = sqDistRow (xv, xOff, yv, yOff, p)
    in
      if Real.isFinite sq andalso sq > 1.0e~280 then Math.sqrt sq
      else
        let
          fun maxD (c, mx) =
            if c >= p then mx
            else maxD (c + 1, Real.max (mx, Real.abs (RealVector.sub (xv, xOff + c) - RealVector.sub (yv, yOff + c))))
          val mx = maxD (0, 0.0)
        in
          if Real.== (mx, 0.0) then 0.0
          else if not (Real.isFinite mx) then Real.posInf
          else
            let
              fun sumS (c, acc) =
                if c >= p then mx * Math.sqrt acc
                else
                  let val r = (RealVector.sub (xv, xOff + c) - RealVector.sub (yv, yOff + c)) / mx
                  in sumS (c + 1, acc + r * r) end
            in
              sumS (0, 0.0)
            end
        end
    end

  fun l2DistRowArr (xv : RealVector.vector, xOff : int, yArr : RealArray.array, yOff : int, p : int) : real =
    let
      val sq = sqDistRowArr (xv, xOff, yArr, yOff, p)
    in
      if Real.isFinite sq andalso sq > 1.0e~280 then Math.sqrt sq
      else
        let
          fun maxD (c, mx) =
            if c >= p then mx
            else maxD (c + 1, Real.max (mx, Real.abs (RealVector.sub (xv, xOff + c) - RealArray.sub (yArr, yOff + c))))
          val mx = maxD (0, 0.0)
        in
          if Real.== (mx, 0.0) then 0.0
          else if not (Real.isFinite mx) then Real.posInf
          else
            let
              fun sumS (c, acc) =
                if c >= p then mx * Math.sqrt acc
                else
                  let val r = (RealVector.sub (xv, xOff + c) - RealArray.sub (yArr, yOff + c)) / mx
                  in sumS (c + 1, acc + r * r) end
            in
              sumS (0, 0.0)
            end
        end
    end

  fun meanFeatureVar (xv : RealVector.vector, n : int, p : int) : real =
    let
      val means = RealArray.array (p, 0.0)
      val fnN = Real.fromInt n
      fun sumR i =
        if i >= n then ()
        else
          let
            val base = i * p
            fun sumC c =
              if c >= p then ()
              else (RealArray.update (means, c, RealArray.sub (means, c) + RealVector.sub (xv, base + c));
                    sumC (c + 1))
          in
            sumC 0;
            sumR (i + 1)
          end
      val () = sumR 0
      val () =
        let fun divC c = if c >= p then () else (RealArray.update (means, c, RealArray.sub (means, c) / fnN); divC (c + 1))
        in divC 0 end
      val vars = RealArray.array (p, 0.0)
      fun varR i =
        if i >= n then ()
        else
          let
            val base = i * p
            fun varC c =
              if c >= p then ()
              else
                let val d = RealVector.sub (xv, base + c) - RealArray.sub (means, c)
                in RealArray.update (vars, c, RealArray.sub (vars, c) + d * d); varC (c + 1) end
          in
            varC 0;
            varR (i + 1)
          end
      val () = varR 0
      fun sumVars (c, acc) =
        if c >= p then acc / Real.fromInt (n * p)
        else sumVars (c + 1, acc + RealArray.sub (vars, c))
    in
      sumVars (0, 0.0)
    end

  fun i64VecFromIntArray (arr : int array, n : int) : Tensor.i64 =
    Tensor.fromList TensorDtype.i64 ([n], List.tabulate (n, fn i => Int64.fromInt (Array.sub (arr, i))))

  (* ---- 1. K-Means (Lloyd & Elkan) & MiniBatch K-Means ---- *)

  fun initKMeansCenters (initMode : kmeans_init, xv : RealVector.vector, n : int, p : int, k : int, gen : Random.gen)
      : RealArray.array * Random.gen =
    let
      val centers = RealArray.array (k * p, 0.0)
      fun copyRow (srcIdx : int, dstIdx : int) : unit =
        let
          val sOff = srcIdx * p
          val dOff = dstIdx * p
          fun lp c =
            if c >= p then ()
            else (RealArray.update (centers, dOff + c, RealVector.sub (xv, sOff + c)); lp (c + 1))
        in
          lp 0
        end
    in
      case initMode of
        RandomInit =>
          let
            val (idxT, gen') = Tensor.randChoice {n = n, k = k, replace = false, weights = NONE} gen
            val idxList = Tensor.toList idxT
            fun fill (j, []) = ()
              | fill (j, idx :: rest) = (copyRow (Int64.toInt idx, j); fill (j + 1, rest))
          in
            fill (0, idxList);
            (centers, gen')
          end
      | KMeansPlusPlus =>
          let
            val nLocalTrials = 2 + Real.floor (Math.ln (Real.fromInt k))
            val (firstIdxW, gen0) = Random.below (Word64.fromInt n) gen
            val firstIdx = Word64.toInt firstIdxW
            val () = copyRow (firstIdx, 0)
            val closestD2 = RealArray.array (n, 0.0)
            fun initD2 (i, pot) =
              if i >= n then pot
              else
                let val d2 = sqDistRow (xv, i * p, xv, firstIdx * p, p)
                in RealArray.update (closestD2, i, d2); initD2 (i + 1, pot + d2) end
            val initPot = initD2 (0, 0.0)

            fun pickCenter (cIdx : int, curPot : real, g : Random.gen) : Random.gen =
              if cIdx >= k then g
              else
                let
                  fun sampleCandidates (t : int, g0 : Random.gen, bestId : int, bestPot : real, bestD2 : RealArray.array option)
                      : int * real * RealArray.array option * Random.gen =
                    if t >= nLocalTrials then (bestId, bestPot, bestD2, g0)
                    else
                      let
                        val (u, g1) = Random.real g0
                        val target = u * curPot
                        fun scan (i, acc) =
                          if i >= n - 1 then n - 1
                          else
                            let val nextAcc = acc + RealArray.sub (closestD2, i)
                            in if nextAcc >= target then i else scan (i + 1, nextAcc) end
                        val cand = scan (0, 0.0)
                        val candD2 = RealArray.array (n, 0.0)
                        fun evalCand (i, pot) =
                          if i >= n then pot
                          else
                            let
                              val d2New = sqDistRow (xv, i * p, xv, cand * p, p)
                              val d2Min = Real.min (RealArray.sub (closestD2, i), d2New)
                            in
                              RealArray.update (candD2, i, d2Min);
                              evalCand (i + 1, pot + d2Min)
                            end
                        val candPot = evalCand (0, 0.0)
                      in
                        if bestId < 0 orelse candPot < bestPot then
                          sampleCandidates (t + 1, g1, cand, candPot, SOME candD2)
                        else
                          sampleCandidates (t + 1, g1, bestId, bestPot, bestD2)
                      end
                  val (chosen, nextPot, nextD2Opt, gNext) = sampleCandidates (0, g, ~1, curPot, NONE)
                  val chosenSafe = if chosen < 0 then cIdx mod n else chosen
                in
                  copyRow (chosenSafe, cIdx);
                  (case nextD2Opt of
                     NONE => ()
                   | SOME arr =>
                       let fun cp i = if i >= n then () else (RealArray.update (closestD2, i, RealArray.sub (arr, i)); cp (i + 1))
                       in cp 0 end);
                  pickCenter (cIdx + 1, nextPot, gNext)
                end
            val genEnd = pickCenter (1, initPot, gen0)
          in
            (centers, genEnd)
          end
    end

  fun updateCentersAndRelocate (xv : RealVector.vector, n : int, p : int, k : int,
                                labels : int array, distSqPerSample : RealArray.array,
                                centers : RealArray.array) : RealArray.array * real =
    let
      val newCenters = RealArray.array (k * p, 0.0)
      val counts = Array.array (k, 0)
      fun accumR i =
        if i >= n then ()
        else
          let
            val lbl = Array.sub (labels, i)
            val xOff = i * p
            val cOff = lbl * p
            fun accumC c =
              if c >= p then ()
              else (RealArray.update (newCenters, cOff + c, RealArray.sub (newCenters, cOff + c) + RealVector.sub (xv, xOff + c));
                    accumC (c + 1))
          in
            Array.update (counts, lbl, Array.sub (counts, lbl) + 1);
            accumC 0;
            accumR (i + 1)
          end
      val () = accumR 0

      (* Relocate empty clusters to farthest assigned points deterministically. *)
      val relocated = Array.array (n, false)
      fun relocateEmpty j =
        if j >= k then ()
        else if Array.sub (counts, j) > 0 then relocateEmpty (j + 1)
        else
          let
            fun findFarthest (i, bestI, bestD2) =
              if i >= n then bestI
              else if Array.sub (relocated, i) then findFarthest (i + 1, bestI, bestD2)
              else
                let
                  val oldLbl = Array.sub (labels, i)
                  val d2 = RealArray.sub (distSqPerSample, i)
                in
                  if Array.sub (counts, oldLbl) > 1 andalso (bestI < 0 orelse d2 > bestD2) then
                    findFarthest (i + 1, i, d2)
                  else
                    findFarthest (i + 1, bestI, bestD2)
                end
            val farIdx = findFarthest (0, ~1, ~1.0)
            val pickIdx =
              if farIdx >= 0 then farIdx
              else
                let
                  fun anyUnrel i =
                    if i >= n then 0
                    else if not (Array.sub (relocated, i)) then i
                    else anyUnrel (i + 1)
                in
                  anyUnrel 0
                end
            val oldLbl = Array.sub (labels, pickIdx)
            val xOff = pickIdx * p
            val oldOff = oldLbl * p
            val newOff = j * p
            fun moveCoords c =
              if c >= p then ()
              else
                let val v = RealVector.sub (xv, xOff + c)
                in
                  RealArray.update (newCenters, oldOff + c, RealArray.sub (newCenters, oldOff + c) - v);
                  RealArray.update (newCenters, newOff + c, v);
                  moveCoords (c + 1)
                end
          in
            Array.update (relocated, pickIdx, true);
            Array.update (counts, oldLbl, Array.sub (counts, oldLbl) - 1);
            Array.update (counts, j, 1);
            Array.update (labels, pickIdx, j);
            RealArray.update (distSqPerSample, pickIdx, 0.0);
            moveCoords 0;
            relocateEmpty (j + 1)
          end
      val () = relocateEmpty 0

      fun normalizeJ j =
        if j >= k then ()
        else
          let
            val cnt = Real.fromInt (Array.sub (counts, j))
            val cOff = j * p
            fun divC c =
              if c >= p then ()
              else (RealArray.update (newCenters, cOff + c, RealArray.sub (newCenters, cOff + c) / cnt); divC (c + 1))
          in
            divC 0;
            normalizeJ (j + 1)
          end
      val () = normalizeJ 0

      fun calcShift (j, acc) =
        if j >= k then acc
        else calcShift (j + 1, acc + sqDistArrArr (centers, j * p, newCenters, j * p, p))
      val shiftSq = calcShift (0, 0.0)
    in
      (newCenters, shiftSq)
    end

  fun assignExactFromCenters (xCont : Tensor.f64, centers : RealArray.array, n : int, p : int, k : int)
      : int array * real =
    let
      val cTensor = Tensor.fromRealVector ([k, p], RealArray.vector centers)
      val d2Mat = Tensor.cdist Tensor.DistSqEuclidean (xCont, cTensor)
      val d2v = Tensor.toRealVector (Tensor.contiguous d2Mat)
      val labels = Array.array (n, 0)
      fun assignR (i, inertiaAcc) =
        if i >= n then inertiaAcc
        else
          let
            val rowOff = i * k
            fun bestJ (j, bJ, bD) =
              if j >= k then (bJ, bD)
              else
                let val d = RealVector.sub (d2v, rowOff + j)
                in if d < bD then bestJ (j + 1, j, d) else bestJ (j + 1, bJ, bD) end
            val (bJ, bD) = bestJ (1, 0, RealVector.sub (d2v, rowOff))
          in
            Array.update (labels, i, bJ);
            assignR (i + 1, inertiaAcc + bD)
          end
      val inertia = assignR (0, 0.0)
    in
      (labels, inertia)
    end

  fun runKMeansSingle (algo : kmeans_algo, xCont : Tensor.f64, xv : RealVector.vector,
                       n : int, p : int, k : int, maxIter : int, tolEff : real,
                       initCenters : RealArray.array)
      : RealArray.array * int array * real * int =
    case algo of
      Lloyd =>
        let
          fun loop (iter : int, curCenters : RealArray.array) =
            let
              val cTensor = Tensor.fromRealVector ([k, p], RealArray.vector curCenters)
              val d2Mat = Tensor.cdist Tensor.DistSqEuclidean (xCont, cTensor)
              val d2v = Tensor.toRealVector (Tensor.contiguous d2Mat)
              val labels = Array.array (n, 0)
              val distSqSample = RealArray.array (n, 0.0)
              fun assignR i =
                if i >= n then ()
                else
                  let
                    val rowOff = i * k
                    fun bestJ (j, bJ, bD) =
                      if j >= k then (bJ, bD)
                      else
                        let val d = RealVector.sub (d2v, rowOff + j)
                        in if d < bD then bestJ (j + 1, j, d) else bestJ (j + 1, bJ, bD) end
                    val (bJ, bD) = bestJ (1, 0, RealVector.sub (d2v, rowOff))
                  in
                    Array.update (labels, i, bJ);
                    RealArray.update (distSqSample, i, bD);
                    assignR (i + 1)
                  end
              val () = assignR 0
              val (nextCenters, shiftSq) =
                updateCentersAndRelocate (xv, n, p, k, labels, distSqSample, curCenters)
              val iter1 = iter + 1
            in
              if shiftSq <= tolEff orelse iter1 >= maxIter then
                let val (finalLabels, inertia) = assignExactFromCenters (xCont, nextCenters, n, p, k)
                in (nextCenters, finalLabels, inertia, iter1) end
              else
                loop (iter1, nextCenters)
            end
        in
          loop (0, initCenters)
        end
    | Elkan =>
        let
          val cTensor0 = Tensor.fromRealVector ([k, p], RealArray.vector initCenters)
          val d0Mat = Tensor.cdist Tensor.DistEuclidean (xCont, cTensor0)
          val d0v = Tensor.toRealVector (Tensor.contiguous d0Mat)
          val labels = Array.array (n, 0)
          val uArr = RealArray.array (n, 0.0)
          val lArr = RealArray.array (n * k, 0.0)
          val rArr = Array.array (n, false)
          val distSqSample = RealArray.array (n, 0.0)

          val () =
            let
              fun initR i =
                if i >= n then ()
                else
                  let
                    val rowOff = i * k
                    fun lpJ (j, bJ, bD) =
                      if j >= k then (bJ, bD)
                      else
                        let val d = RealVector.sub (d0v, rowOff + j)
                        in
                          RealArray.update (lArr, rowOff + j, d);
                          if d < bD then lpJ (j + 1, j, d) else lpJ (j + 1, bJ, bD)
                        end
                    val (bJ, bD) = lpJ (0, 0, Real.posInf)
                  in
                    Array.update (labels, i, bJ);
                    RealArray.update (uArr, i, bD);
                    RealArray.update (distSqSample, i, bD * bD);
                    initR (i + 1)
                  end
            in
              initR 0
            end

          val (centers1, shiftSq1) =
            updateCentersAndRelocate (xv, n, p, k, labels, distSqSample, initCenters)
          val deltaArr = RealArray.array (k, 0.0)
          val cDistArr = RealArray.array (k * k, 0.0)
          val sArr = RealArray.array (k, 0.0)

          fun updateBoundsAfterMove (oldC : RealArray.array, newC : RealArray.array) : unit =
            let
              fun compDelta j =
                if j >= k then ()
                else (RealArray.update (deltaArr, j, Math.sqrt (sqDistArrArr (oldC, j * p, newC, j * p, p)));
                      compDelta (j + 1))
              val () = compDelta 0
              fun updSample i =
                if i >= n then ()
                else
                  let
                    val a = Array.sub (labels, i)
                    val da = RealArray.sub (deltaArr, a)
                    val rowOff = i * k
                    fun updJ j =
                      if j >= k then ()
                      else
                        let val lv = RealArray.sub (lArr, rowOff + j) - RealArray.sub (deltaArr, j)
                        in
                          RealArray.update (lArr, rowOff + j, if lv < 0.0 then 0.0 else lv);
                          updJ (j + 1)
                        end
                  in
                    RealArray.update (uArr, i, RealArray.sub (uArr, i) + da);
                    Array.update (rArr, i, true);
                    updJ 0;
                    updSample (i + 1)
                  end
            in
              updSample 0
            end

          fun computeCenterHalfDists (curC : RealArray.array) : unit =
            let
              fun lpJ j =
                if j >= k then ()
                else
                  let
                    fun lpM m =
                      if m >= k then ()
                      else if m = j then
                        (RealArray.update (cDistArr, j * k + m, 0.0); lpM (m + 1))
                      else if m < j then
                        (RealArray.update (cDistArr, j * k + m, RealArray.sub (cDistArr, m * k + j));
                         lpM (m + 1))
                      else
                        let val d = Math.sqrt (sqDistArrArr (curC, j * p, curC, m * p, p))
                        in RealArray.update (cDistArr, j * k + m, d); lpM (m + 1) end
                  in
                    lpM 0;
                    lpJ (j + 1)
                  end
              val () = lpJ 0
              fun compS j =
                if j >= k then ()
                else
                  let
                    fun minOther (m, mn) =
                      if m >= k then mn
                      else if m = j then minOther (m + 1, mn)
                      else minOther (m + 1, Real.min (mn, RealArray.sub (cDistArr, j * k + m)))
                    val mn = if k <= 1 then 0.0 else minOther (0, Real.posInf)
                  in
                    RealArray.update (sArr, j, 0.5 * mn);
                    compS (j + 1)
                  end
            in
              compS 0
            end

          fun elkanAssign (curC : RealArray.array) : unit =
            let
              val () = computeCenterHalfDists curC
              fun ptLoop i =
                if i >= n then ()
                else
                  let
                    val rowOff = i * k
                    val xOff = i * p
                    val curA = ref (Array.sub (labels, i))
                    val curU = ref (RealArray.sub (uArr, i))
                    val () =
                      if !curU <= RealArray.sub (sArr, !curA) then ()
                      else
                        let
                          fun scanJ j =
                            if j >= k then ()
                            else
                              let val a = !curA
                              in
                                if j <> a
                                   andalso !curU > RealArray.sub (lArr, rowOff + j)
                                   andalso !curU > 0.5 * RealArray.sub (cDistArr, a * k + j) then
                                  let
                                    val () =
                                      if Array.sub (rArr, i) then
                                        let val dA = Math.sqrt (sqDistRowArr (xv, xOff, curC, a * p, p))
                                        in
                                          curU := dA;
                                          RealArray.update (uArr, i, dA);
                                          RealArray.update (lArr, rowOff + a, dA);
                                          Array.update (rArr, i, false)
                                        end
                                      else ()
                                    val okStill =
                                      !curU > RealArray.sub (lArr, rowOff + j)
                                      andalso !curU > 0.5 * RealArray.sub (cDistArr, a * k + j)
                                  in
                                    if okStill then
                                      let val dj = Math.sqrt (sqDistRowArr (xv, xOff, curC, j * p, p))
                                      in
                                        RealArray.update (lArr, rowOff + j, dj);
                                        if dj < !curU orelse (Real.== (dj, !curU) andalso j < a) then
                                          (curA := j;
                                           curU := dj;
                                           Array.update (labels, i, j);
                                           RealArray.update (uArr, i, dj))
                                        else ()
                                      end
                                    else ()
                                  end
                                else ();
                                scanJ (j + 1)
                              end
                        in
                          scanJ 0
                        end
                    val finalD =
                      if Array.sub (rArr, i) then
                        let val d = Math.sqrt (sqDistRowArr (xv, xOff, curC, (!curA) * p, p))
                        in
                          RealArray.update (uArr, i, d);
                          RealArray.update (lArr, rowOff + (!curA), d);
                          Array.update (rArr, i, false);
                          d
                        end
                      else !curU
                  in
                    RealArray.update (distSqSample, i, finalD * finalD);
                    ptLoop (i + 1)
                  end
            in
              ptLoop 0
            end

          fun loop (iter : int, oldC : RealArray.array, curC : RealArray.array, shiftSq : real) =
            if shiftSq <= tolEff orelse iter >= maxIter then
              let val (finalLabels, inertia) = assignExactFromCenters (xCont, curC, n, p, k)
              in (curC, finalLabels, inertia, iter) end
            else
              let
                val () = updateBoundsAfterMove (oldC, curC)
                val () = elkanAssign curC
                val (nextC, nextShift) = updateCentersAndRelocate (xv, n, p, k, labels, distSqSample, curC)
              in
                loop (iter + 1, curC, nextC, nextShift)
              end
        in
          loop (1, initCenters, centers1, shiftSq1)
        end

  fun fitKMeans (cfg : kmeans_config) (x : Tensor.f64) : kmeans_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val k = #nClusters cfg
      val () = checkClusterLimit ("nClusters", k)
      val () = checkPosInt ("nInit", #nInit cfg)
      val () = checkIterLimit ("maxIter", #maxIter cfg)
      val () = checkNonNegReal ("tol", #tol cfg)
      val () =
        if n < k then
          MlError.fail (MlError.InvalidInput,
            "nSamples (" ^ Int.toString n ^ ") must be >= nClusters (" ^ Int.toString k ^ ")")
        else ()
      val xContOrig = Tensor.contiguous x
      val xvOrig = Tensor.toRealVector xContOrig
      val scaleAbs = maxAbsRv xvOrig
      val useRescale = scaleAbs > 1.0e140 orelse (scaleAbs > 0.0 andalso scaleAbs < 1.0e~140)
      val xCont =
        if useRescale then
          Tensor.fromRealVector ([n, p], RealVector.map (fn v => v / scaleAbs) xvOrig)
        else xContOrig
      val xv = if useRescale then Tensor.toRealVector xCont else xvOrig
      val mVar = meanFeatureVar (xv, n, p)
      val tolEff = if mVar > 0.0 then #tol cfg * mVar else #tol cfg

      fun runTries (t : int, g : Random.gen,
                    bestOpt : (RealArray.array * int array * real * int) option) =
        if t >= #nInit cfg then
          case bestOpt of
            SOME b => b
          | NONE => MlError.fail (MlError.InvalidConfig, "nInit must be >= 1")
        else
          let
            val (initC, g') = initKMeansCenters (#init cfg, xv, n, p, k, g)
            val res as (_, _, inertia, _) =
              runKMeansSingle (#algo cfg, xCont, xv, n, p, k, #maxIter cfg, tolEff, initC)
            val bestNext =
              case bestOpt of
                NONE => SOME res
              | SOME (b as (_, _, bInert, _)) =>
                  if inertia < bInert then SOME res else SOME b
          in
            runTries (t + 1, g', bestNext)
          end

      val (bestC0, bestLbl, bestInertia0, bestIter) =
        runTries (0, Random.fromSeed (#seed cfg), NONE)
      val bestCentersVec =
        if useRescale then RealVector.map (fn v => v * scaleAbs) (RealArray.vector bestC0)
        else RealArray.vector bestC0
      val bestInertia =
        if useRescale then bestInertia0 * scaleAbs * scaleAbs
        else bestInertia0
      val countsArr = RealArray.array (k, 0.0)
      val () =
        let fun lp i = if i >= n then () else (let val c = Array.sub (bestLbl, i) in RealArray.update (countsArr, c, RealArray.sub (countsArr, c) + 1.0) end; lp (i + 1))
        in lp 0 end
    in
      {
        centers = Tensor.fromRealVector ([k, p], bestCentersVec),
        labels = i64VecFromIntArray (bestLbl, n),
        inertia = bestInertia,
        nIter = bestIter,
        nFeatures = p,
        counts = RealArray.vector countsArr
      }
    end

  fun predictKMeans (m : kmeans_model) (x : Tensor.f64) : Tensor.i64 =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkFeatureMatch (#nFeatures m, p, "predictKMeans")
      val k = Tensor.dim (#centers m, 0)
      val xCont = Tensor.contiguous x
      val dMat = Tensor.cdist Tensor.DistEuclidean (xCont, #centers m)
      val dv = Tensor.toRealVector (Tensor.contiguous dMat)
      val lbl = Array.array (n, 0)
      fun lp i =
        if i >= n then ()
        else
          let
            val rowOff = i * k
            fun bestJ (j, bJ, bD) =
              if j >= k then bJ
              else
                let val d = RealVector.sub (dv, rowOff + j)
                in if d < bD then bestJ (j + 1, j, d) else bestJ (j + 1, bJ, bD) end
          in
            Array.update (lbl, i, bestJ (1, 0, RealVector.sub (dv, rowOff)));
            lp (i + 1)
          end
      val () = lp 0
    in
      i64VecFromIntArray (lbl, n)
    end

  fun transformKMeans (m : kmeans_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (_, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkFeatureMatch (#nFeatures m, p, "transformKMeans")
    in
      Tensor.cdist Tensor.DistEuclidean (Tensor.contiguous x, #centers m)
    end

  fun kmeansInfo (m : kmeans_model) =
    {centers = #centers m, labels = #labels m, inertia = #inertia m, nIter = #nIter m}

  fun kmeansCenters (m : kmeans_model) : Tensor.f64 = #centers m

  fun fromKMeansSpec ({centers, labels, inertia, nIter} : {centers : Tensor.f64, labels : Tensor.i64, inertia : real, nIter : int}) : kmeans_model =
    let
      val (k, p) = MlMatrix.validateDense2d {allowNaN = false} centers
      val () = checkClusterLimit ("nClusters", k)
      val n =
        case Tensor.shape labels of
          [len] => len
        | _ => MlError.fail (MlError.ShapeMismatch, "fromKMeansSpec: labels must be 1-D")
      val () =
        if n > #maxSamples MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "fromKMeansSpec: label count exceeds maxSamples")
        else ()
      val () = checkNonNegReal ("fromKMeansSpec inertia", inertia)
      val () = if nIter < 0 then MlError.fail (MlError.InvalidInput, "fromKMeansSpec: nIter must be >= 0") else ()
      val countsArr = RealArray.array (k, 0.0)
      val () =
        List.app (fn lbl64 =>
          let val c = Int64.toInt lbl64
          in
            if c < 0 orelse c >= k then
              MlError.fail (MlError.InvalidLabel, "fromKMeansSpec: label out of [0, nClusters)")
            else
              RealArray.update (countsArr, c, RealArray.sub (countsArr, c) + 1.0)
          end) (Tensor.toList labels)
    in
      {
        centers = Tensor.contiguous centers,
        labels = Tensor.contiguous labels,
        inertia = inertia,
        nIter = nIter,
        nFeatures = p,
        counts = RealArray.vector countsArr
      }
    end

  fun miniBatchStep (xv : RealVector.vector, batchIdx : int list, p : int, k : int,
                     centers : RealArray.array, counts : RealArray.array) : real * real =
    let
      val bLen = List.length batchIdx
      val oldCenters = RealArray.array (k * p, 0.0)
      val () = RealArray.copy {src = centers, dst = oldCenters, di = 0}
      val batchSums = RealArray.array (k * p, 0.0)
      val batchCounts = Array.array (k, 0)
      fun assignLoop ([], inertiaAcc) = inertiaAcc
        | assignLoop (idx :: rest, inertiaAcc) =
            let
              val xOff = idx * p
              fun bestJ (j, bJ, bD) =
                if j >= k then (bJ, bD)
                else
                  let val d = sqDistRowArr (xv, xOff, centers, j * p, p)
                  in if d < bD then bestJ (j + 1, j, d) else bestJ (j + 1, bJ, bD) end
              val (bJ, bD) = bestJ (0, 0, Real.posInf)
              val sOff = bJ * p
              fun addC c =
                if c >= p then ()
                else (RealArray.update (batchSums, sOff + c, RealArray.sub (batchSums, sOff + c) + RealVector.sub (xv, xOff + c));
                      addC (c + 1))
            in
              Array.update (batchCounts, bJ, Array.sub (batchCounts, bJ) + 1);
              addC 0;
              assignLoop (rest, inertiaAcc + bD)
            end
      val batchInertia = assignLoop (batchIdx, 0.0) / Real.fromInt (Int.max (1, bLen))
      fun updateC j =
        if j >= k then ()
        else
          let
            val m = Array.sub (batchCounts, j)
          in
            if m > 0 then
              let
                val oldCnt = RealArray.sub (counts, j)
                val newCnt = oldCnt + Real.fromInt m
                val cOff = j * p
                fun updCoord c =
                  if c >= p then ()
                  else
                    let
                      val v = (oldCnt * RealArray.sub (centers, cOff + c) + RealArray.sub (batchSums, cOff + c)) / newCnt
                    in
                      RealArray.update (centers, cOff + c, v);
                      updCoord (c + 1)
                    end
              in
                updCoord 0;
                RealArray.update (counts, j, newCnt)
              end
            else ();
            updateC (j + 1)
          end
      val () = updateC 0
      val shiftSq =
        let fun lp (j, acc) = if j >= k then acc else lp (j + 1, acc + sqDistArrArr (oldCenters, j * p, centers, j * p, p))
        in lp (0, 0.0) end
    in
      (batchInertia, shiftSq)
    end

  fun partialFitMiniBatchKMeans (cfg : minibatch_config) (prevOpt : kmeans_model option) (x : Tensor.f64) : kmeans_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val k = #nClusters cfg
      val () = checkClusterLimit ("nClusters", k)
      val () = checkPosInt ("batchSize", #batchSize cfg)
      val () = checkIterLimit ("maxIter", #maxIter cfg)
      val () = checkNonNegReal ("tol", #tol cfg)
      val xCont = Tensor.contiguous x
      val xv = Tensor.toRealVector xCont
      val (centers, counts) =
        case prevOpt of
          NONE =>
            let
              val () =
                if n < k then
                  MlError.fail (MlError.InvalidInput,
                    "first batch nSamples (" ^ Int.toString n ^ ") must be >= nClusters (" ^ Int.toString k ^ ")")
                else ()
              val (initC, _) = initKMeansCenters (KMeansPlusPlus, xv, n, p, k, Random.fromSeed (#seed cfg))
            in
              (initC, RealArray.array (k, 0.0))
            end
        | SOME prev =>
            let
              val () = checkFeatureMatch (#nFeatures prev, p, "partialFitMiniBatchKMeans")
              val prevK = Tensor.dim (#centers prev, 0)
              val () =
                if prevK <> k then
                  MlError.fail (MlError.ShapeMismatch, "partialFitMiniBatchKMeans: nClusters mismatch")
                else ()
              val cArr = RealArray.array (k * p, 0.0)
              val () = RealArray.copyVec {src = Tensor.toRealVector (Tensor.contiguous (#centers prev)), dst = cArr, di = 0}
              val cntArr = RealArray.array (k, 0.0)
              val () = RealArray.copyVec {src = #counts prev, dst = cntArr, di = 0}
            in
              (cArr, cntArr)
            end
      val allIdx = List.tabulate (n, fn i => i)
      val _ = miniBatchStep (xv, allIdx, p, k, centers, counts)
      val (labels, inertia) = assignExactFromCenters (xCont, centers, n, p, k)
      val prevIter = case prevOpt of NONE => 0 | SOME prev => #nIter prev
    in
      {
        centers = Tensor.fromRealVector ([k, p], RealArray.vector centers),
        labels = i64VecFromIntArray (labels, n),
        inertia = inertia,
        nIter = prevIter + 1,
        nFeatures = p,
        counts = RealArray.vector counts
      }
    end

  fun fitMiniBatchKMeans (cfg : minibatch_config) (x : Tensor.f64) : kmeans_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val k = #nClusters cfg
      val () = checkClusterLimit ("nClusters", k)
      val () = checkPosInt ("batchSize", #batchSize cfg)
      val () = checkIterLimit ("maxIter", #maxIter cfg)
      val () = checkNonNegReal ("tol", #tol cfg)
      val () = checkPosInt ("maxNoImprovement", #maxNoImprovement cfg)
      val () = checkNonNegReal ("reassignmentRatio", #reassignmentRatio cfg)
      val () =
        if n < k then
          MlError.fail (MlError.InvalidInput,
            "nSamples (" ^ Int.toString n ^ ") must be >= nClusters (" ^ Int.toString k ^ ")")
        else ()
      val xCont = Tensor.contiguous x
      val xv = Tensor.toRealVector xCont
      val (centers, gen0) = initKMeansCenters (KMeansPlusPlus, xv, n, p, k, Random.fromSeed (#seed cfg))
      val counts = RealArray.array (k, 0.0)
      val bSize = Int.min (n, #batchSize cfg)
      val tolEff = #tol cfg * meanFeatureVar (xv, n, p)
      val reassRatio = #reassignmentRatio cfg

      fun reassignLowCount (bIdx : int list, g : Random.gen) : Random.gen =
        if reassRatio <= 0.0 orelse List.null bIdx then g
        else
          let
            fun findMaxCnt (j, mx) =
              if j >= k then mx
              else findMaxCnt (j + 1, Real.max (mx, RealArray.sub (counts, j)))
            val maxCnt = findMaxCnt (0, 0.0)
            val cutoff = reassRatio * maxCnt
          in
            if maxCnt <= 0.0 then g
            else
              let
                val bVec = Vector.fromList bIdx
                val bLen = Vector.length bVec
                fun scanC (j, gCur) =
                  if j >= k then gCur
                  else if RealArray.sub (counts, j) < cutoff then
                    let
                      val (rw, gNext) = Random.below (Word64.fromInt bLen) gCur
                      val pt = Vector.sub (bVec, Word64.toInt rw)
                      val xOff = pt * p
                      val cOff = j * p
                      fun cp c =
                        if c >= p then ()
                        else (RealArray.update (centers, cOff + c, RealVector.sub (xv, xOff + c)); cp (c + 1))
                    in
                      cp 0;
                      RealArray.update (counts, j, 0.0);
                      scanC (j + 1, gNext)
                    end
                  else scanC (j + 1, gCur)
              in
                scanC (0, g)
              end
          end

      fun loop (iter : int, g : Random.gen, ewmaOpt : real option, bestInertia : real, noImp : int) =
        if iter >= #maxIter cfg then iter
        else
          let
            val (idxT, g1) = Tensor.randChoice {n = n, k = bSize, replace = false, weights = NONE} g
            val bIdx = List.map Int64.toInt (Tensor.toList idxT)
            val (bInertia, shiftSq) = miniBatchStep (xv, bIdx, p, k, centers, counts)
            val g' = if iter > 0 then reassignLowCount (bIdx, g1) else g1
            val ewma =
              case ewmaOpt of
                NONE => bInertia
              | SOME prev => 0.9 * prev + 0.1 * bInertia
            val (bestNext, noImpNext) =
              if ewma < bestInertia - 1.0e~12 then (ewma, 0)
              else (bestInertia, noImp + 1)
            val iter1 = iter + 1
          in
            if noImpNext >= #maxNoImprovement cfg orelse (tolEff > 0.0 andalso shiftSq <= tolEff) then
              iter1
            else
              loop (iter1, g', SOME ewma, bestNext, noImpNext)
          end
      val nIter = loop (0, gen0, NONE, Real.posInf, 0)
      val (labels, inertia) = assignExactFromCenters (xCont, centers, n, p, k)
    in
      {
        centers = Tensor.fromRealVector ([k, p], RealArray.vector centers),
        labels = i64VecFromIntArray (labels, n),
        inertia = inertia,
        nIter = nIter,
        nFeatures = p,
        counts = RealArray.vector counts
      }
    end

  (* ---- 2. K-Medoids (FasterPAM) ---- *)

  fun fitKMedoids (cfg : kmedoids_config) (x : Tensor.f64) : kmedoids_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val k = #nClusters cfg
      val () = checkClusterLimit ("nClusters", k)
      val () = checkIterLimit ("maxIter", #maxIter cfg)
      val () = validateDistMetric (#metric cfg)
      val () =
        if n < k then
          MlError.fail (MlError.InvalidInput,
            "nSamples (" ^ Int.toString n ^ ") must be >= nClusters (" ^ Int.toString k ^ ")")
        else ()
      val () = checkQuadraticLimit ("KMedoids", n, 8)
      val xCont = Tensor.contiguous x
      val dMat = Tensor.pdist (#metric cfg) xCont
      val dv = Tensor.toRealVector (Tensor.contiguous dMat)
      fun dist (i, j) = RealVector.sub (dv, i * n + j)
    in
      if k = 1 then
        let
          fun bestMed (i, bI, bS) =
            if i >= n then (bI, bS)
            else
              let
                fun rowSum (j, acc) = if j >= n then acc else rowSum (j + 1, acc + dist (i, j))
                val s = rowSum (0, 0.0)
              in
                if bI < 0 orelse s < bS then bestMed (i + 1, i, s) else bestMed (i + 1, bI, bS)
              end
          val (m0, loss0) = bestMed (0, ~1, Real.posInf)
          val medIdxTensor = Tensor.fromList TensorDtype.i64 ([1], [Int64.fromInt m0])
          val medoidsTensor = MlMatrix.takeRows (xCont, medIdxTensor)
        in
          {
            medoidIndices = medIdxTensor,
            medoids = medoidsTensor,
            labels = Tensor.zeros TensorDtype.i64 [n],
            inertia = loss0,
            nIter = if n <= 1 then 0 else 1,
            metric = #metric cfg,
            nFeatures = p
          }
        end
      else
      let
      val medoids = Array.array (k, 0)
      val isMedoid = Array.array (n, false)

      val () =
        case #init cfg of
          RandomMedoids =>
            let
              val (idxT, _) = Tensor.randChoice {n = n, k = k, replace = false, weights = NONE} (Random.fromSeed (#seed cfg))
              fun fill (m, []) = ()
                | fill (m, id :: rest) =
                    let val idx = Int64.toInt id
                    in Array.update (medoids, m, idx); Array.update (isMedoid, idx, true); fill (m + 1, rest) end
            in
              fill (0, Tensor.toList idxT)
            end
        | KMedoidsPlusPlus =>
            let
              val (firstW, g0) = Random.below (Word64.fromInt n) (Random.fromSeed (#seed cfg))
              val first = Word64.toInt firstW
              val () = (Array.update (medoids, 0, first); Array.update (isMedoid, first, true))
              val minD = RealArray.tabulate (n, fn i => dist (i, first))
              fun addNext (m, g) =
                if m >= k then ()
                else
                  let
                    fun maxD (i, mx) = if i >= n then mx else maxD (i + 1, Real.max (mx, RealArray.sub (minD, i)))
                    val mx = maxD (0, 0.0)
                    val (u, g') = Random.real g
                    val cand =
                      if mx <= 0.0 orelse not (Real.isFinite mx) then
                        let fun firstFree i = if not (Array.sub (isMedoid, i)) then i else firstFree (i + 1)
                        in firstFree 0 end
                      else
                        let
                          val wArr = RealArray.tabulate (n, fn i =>
                            let val r = RealArray.sub (minD, i) / mx in r * r end)
                          fun sumW (i, acc) = if i >= n then acc else sumW (i + 1, acc + RealArray.sub (wArr, i))
                          val tot = sumW (0, 0.0)
                          val target = u * tot
                          fun scan (i, acc, lastFree) =
                            if i >= n then lastFree
                            else
                              let
                                val lf = if not (Array.sub (isMedoid, i)) then i else lastFree
                                val nextAcc = acc + RealArray.sub (wArr, i)
                              in
                                if not (Array.sub (isMedoid, i)) andalso nextAcc >= target then i
                                else scan (i + 1, nextAcc, lf)
                              end
                        in
                          scan (0, 0.0, 0)
                        end
                    val () = (Array.update (medoids, m, cand); Array.update (isMedoid, cand, true))
                    fun upd i =
                      if i >= n then ()
                      else
                        (RealArray.update (minD, i, Real.min (RealArray.sub (minD, i), dist (i, cand)));
                         upd (i + 1))
                  in
                    upd 0;
                    addNext (m + 1, g')
                  end
            in
              addNext (1, g0)
            end
        | BuildInit =>
            let
              fun bestFirst (i, bI, bS) =
                if i >= n then bI
                else
                  let
                    fun rowSum (j, acc) = if j >= n then acc else rowSum (j + 1, acc + dist (i, j))
                    val s = rowSum (0, 0.0)
                  in
                    if bI < 0 orelse s < bS then bestFirst (i + 1, i, s) else bestFirst (i + 1, bI, bS)
                  end
              val m0 = bestFirst (0, ~1, Real.posInf)
              val () = (Array.update (medoids, 0, m0); Array.update (isMedoid, m0, true))
              val curMinD = RealArray.tabulate (n, fn i => dist (i, m0))
              fun addBuild m =
                if m >= k then ()
                else
                  let
                    fun evalCand (xc, bC, bGain) =
                      if xc >= n then bC
                      else if Array.sub (isMedoid, xc) then evalCand (xc + 1, bC, bGain)
                      else
                        let
                          fun gainLp (j, gAcc) =
                            if j >= n then gAcc
                            else
                              let val diff = RealArray.sub (curMinD, j) - dist (j, xc)
                              in gainLp (j + 1, gAcc + (if diff > 0.0 then diff else 0.0)) end
                          val g = gainLp (0, 0.0)
                        in
                          if bC < 0 orelse g > bGain then evalCand (xc + 1, xc, g)
                          else evalCand (xc + 1, bC, bGain)
                        end
                    val chosen = evalCand (0, ~1, ~1.0)
                    val () = (Array.update (medoids, m, chosen); Array.update (isMedoid, chosen, true))
                    fun upd j =
                      if j >= n then ()
                      else (RealArray.update (curMinD, j, Real.min (RealArray.sub (curMinD, j), dist (j, chosen))); upd (j + 1))
                  in
                    upd 0;
                    addBuild (m + 1)
                  end
            in
              addBuild 1
            end

      val nearest = Array.array (n, 0)
      val dNearest = RealArray.array (n, 0.0)
      val dSecond = RealArray.array (n, 0.0)
      val remLoss = RealArray.array (k, 0.0)

      fun recomputeCaches () : real =
        let
          fun clr m = if m >= k then () else (RealArray.update (remLoss, m, 0.0); clr (m + 1))
          val () = clr 0
          fun ptLoop (oIdx, totLoss) =
            if oIdx >= n then totLoss
            else
              let
                fun scanM (m, m1, d1, d2) =
                  if m >= k then (m1, d1, d2)
                  else
                    let val d = dist (oIdx, Array.sub (medoids, m))
                    in
                      if d < d1 then scanM (m + 1, m, d, d1)
                      else if d < d2 then scanM (m + 1, m1, d1, d)
                      else scanM (m + 1, m1, d1, d2)
                    end
                val (m1, d1, d2) = scanM (0, 0, Real.posInf, Real.posInf)
              in
                Array.update (nearest, oIdx, m1);
                RealArray.update (dNearest, oIdx, d1);
                RealArray.update (dSecond, oIdx, d2);
                RealArray.update (remLoss, m1, RealArray.sub (remLoss, m1) + (d2 - d1));
                ptLoop (oIdx + 1, totLoss + d1)
              end
        in
          ptLoop (0, 0.0)
        end

      val initLoss = recomputeCaches ()
      val deltaTD = RealArray.array (k, 0.0)

      fun fasterPam (iter : int, curLoss : real) : int * real =
        if iter >= #maxIter cfg then (iter, curLoss)
        else
          let
            val swapped = ref false
            val lossRef = ref curLoss
            fun candLoop xc =
              if xc >= n then ()
              else if Array.sub (isMedoid, xc) then candLoop (xc + 1)
              else
                let
                  fun initDelta m =
                    if m >= k then ()
                    else (RealArray.update (deltaTD, m, RealArray.sub (remLoss, m)); initDelta (m + 1))
                  val () = initDelta 0
                  fun accObj (oIdx, dXc) =
                    if oIdx >= n then dXc
                    else
                      let
                        val doVal = dist (oIdx, xc)
                        val dn = RealArray.sub (dNearest, oIdx)
                        val ds = RealArray.sub (dSecond, oIdx)
                        val m = Array.sub (nearest, oIdx)
                      in
                        if doVal < dn then
                          (RealArray.update (deltaTD, m, RealArray.sub (deltaTD, m) + dn - ds);
                           accObj (oIdx + 1, dXc + doVal - dn))
                        else if doVal < ds then
                          (RealArray.update (deltaTD, m, RealArray.sub (deltaTD, m) + doVal - ds);
                           accObj (oIdx + 1, dXc))
                        else
                          accObj (oIdx + 1, dXc)
                      end
                  val dXc = accObj (0, 0.0)
                  fun bestSlot (m, bM, bVal) =
                    if m >= k then (bM, bVal)
                    else
                      let val v = dXc + RealArray.sub (deltaTD, m)
                      in if v < bVal then bestSlot (m + 1, m, v) else bestSlot (m + 1, bM, bVal) end
                  val (bestM, bestDelta) = bestSlot (0, 0, Real.posInf)
                in
                  if bestDelta < ~1.0e~12 * (1.0 + !lossRef) then
                    let
                      val oldMed = Array.sub (medoids, bestM)
                    in
                      Array.update (isMedoid, oldMed, false);
                      Array.update (isMedoid, xc, true);
                      Array.update (medoids, bestM, xc);
                      lossRef := recomputeCaches ();
                      swapped := true
                    end
                  else ();
                  candLoop (xc + 1)
                end
            val () = candLoop 0
            val iter1 = iter + 1
          in
            if not (!swapped) then (iter1, !lossRef)
            else fasterPam (iter1, !lossRef)
          end

      val (nIter, finalInertia) =
        if k >= n then (0, initLoss) else fasterPam (0, initLoss)
      val medIdxTensor = i64VecFromIntArray (medoids, k)
      val medoidsTensor = MlMatrix.takeRows (xCont, medIdxTensor)
    in
      {
        medoidIndices = medIdxTensor,
        medoids = medoidsTensor,
        labels = i64VecFromIntArray (nearest, n),
        inertia = finalInertia,
        nIter = nIter,
        metric = #metric cfg,
        nFeatures = p
      }
      end
    end

  fun transformKMedoids (m : kmedoids_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (_, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkFeatureMatch (#nFeatures m, p, "transformKMedoids")
    in
      Tensor.cdist (#metric m) (Tensor.contiguous x, #medoids m)
    end

  fun predictKMedoids (m : kmedoids_model) (x : Tensor.f64) : Tensor.i64 =
    let
      val dMat = transformKMedoids m x
      val n = Tensor.dim (dMat, 0)
      val k = Tensor.dim (dMat, 1)
      val dv = Tensor.toRealVector (Tensor.contiguous dMat)
      val lbl = Array.array (n, 0)
      fun lp i =
        if i >= n then ()
        else
          let
            val rowOff = i * k
            fun bestJ (j, bJ, bD) =
              if j >= k then bJ
              else
                let val d = RealVector.sub (dv, rowOff + j)
                in if d < bD then bestJ (j + 1, j, d) else bestJ (j + 1, bJ, bD) end
          in
            Array.update (lbl, i, bestJ (1, 0, RealVector.sub (dv, rowOff)));
            lp (i + 1)
          end
      val () = lp 0
    in
      i64VecFromIntArray (lbl, n)
    end

  fun kmedoidsInfo (m : kmedoids_model) =
    {
      medoidIndices = #medoidIndices m,
      medoids = #medoids m,
      labels = #labels m,
      inertia = #inertia m,
      nIter = #nIter m
    }

  (* ---- 3. Density Clustering: DBSCAN, OPTICS, HDBSCAN ---- *)

  fun fitDbscan (cfg : dbscan_config) (x : Tensor.f64) : dbscan_result =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkPosReal ("Dbscan eps", #eps cfg)
      val () = checkPosInt ("Dbscan minSamples", #minSamples cfg)
      val () = checkPosInt ("Dbscan leafSize", #leafSize cfg)
      val xCont = Tensor.contiguous x
      val idx = MlNeighbors.fitIndex {algo = #algo cfg, metric = #metric cfg, leafSize = #leafSize cfg}
                  (MlMatrix.Dense xCont)
      val {indices = nbrIdxVec, ...} = MlNeighbors.radiusNeighbors idx {x = MlMatrix.Dense xCont, radius = #eps cfg}
      val nbrs = Vector.tabulate (n, fn i => List.map Int64.toInt (Tensor.toList (Vector.sub (nbrIdxVec, i))))
      val isCore = Vector.tabulate (n, fn i => List.length (Vector.sub (nbrs, i)) >= #minSamples cfg)
      val labels = Array.array (n, ~1)

      fun expandCluster (seed : int, cid : int) : unit =
        let
          fun bfs [] = ()
            | bfs (q :: qs) =
                let
                  val extra =
                    if Vector.sub (isCore, q) then
                      List.foldl (fn (nb, acc) =>
                        if Array.sub (labels, nb) = ~1 then
                          (Array.update (labels, nb, cid); nb :: acc)
                        else acc) qs (Vector.sub (nbrs, q))
                    else qs
                in
                  bfs extra
                end
        in
          Array.update (labels, seed, cid);
          bfs [seed]
        end

      fun scanPts (i, nextCid) =
        if i >= n then ()
        else if Array.sub (labels, i) = ~1 andalso Vector.sub (isCore, i) then
          (expandCluster (i, nextCid); scanPts (i + 1, nextCid + 1))
        else scanPts (i + 1, nextCid)
      val () = scanPts (0, 0)

      val coreListRev =
        let
          fun collect (i, acc) =
            if i >= n then acc
            else if Vector.sub (isCore, i) then collect (i + 1, Int64.fromInt i :: acc)
            else collect (i + 1, acc)
        in
          collect (0, [])
        end
      val coreList = List.rev coreListRev
      val coreIdxTensor = Tensor.fromList TensorDtype.i64 ([List.length coreList], coreList)
      val components =
        if List.null coreList then Tensor.zeros TensorDtype.f64 [0, Tensor.dim (xCont, 1)]
        else MlMatrix.takeRows (xCont, coreIdxTensor)
    in
      {
        labels = i64VecFromIntArray (labels, n),
        coreIndices = coreIdxTensor,
        components = components
      }
    end

  fun dbscanLabels (r : dbscan_result) : Tensor.i64 = #labels r
  fun dbscanCoreSampleIndices (r : dbscan_result) : Tensor.i64 = #coreIndices r
  fun dbscanComponents (r : dbscan_result) : Tensor.f64 = #components r

  (* ---- OPTICS ---- *)

  fun sortPairsAsc (xs : (int * real) list) : (int * real) list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            if #2 x < #2 y orelse (Real.== (#2 x, #2 y) andalso #1 x <= #1 y) then
              x :: merge (xs, y :: ys)
            else y :: merge (x :: xs, ys)
      fun msort [] = []
        | msort [x] = [x]
        | msort ls =
            let
              val h = List.length ls div 2
              val a = List.take (ls, h)
              val b = List.drop (ls, h)
            in
              merge (msort a, msort b)
            end
    in
      msort xs
    end

  fun opticsXiExtract (reach : RealArray.array, ord : int array, n : int,
                       xi : real, minClusterSize : int) : int array =
    let
      val labels = Array.array (n, ~1)
      val oneMinusXi = 1.0 - xi
      fun rVal idx =
        if idx < n then RealArray.sub (reach, Array.sub (ord, idx))
        else Real.posInf
      fun isSteepDown i =
        if i + 1 >= n then false
        else
          let
            val r0 = rVal i
            val r1 = rVal (i + 1)
          in
            if not (Real.isFinite r1) then false
            else if not (Real.isFinite r0) then true
            else if Real.== (xi, 0.0) then r1 < r0
            else r1 <= r0 * oneMinusXi
          end
      fun isSteepUp i =
        if i >= n then false
        else
          let
            val r0 = rVal i
            val r1 = rVal (i + 1)
          in
            if not (Real.isFinite r0) then false
            else if not (Real.isFinite r1) then true
            else if Real.== (xi, 0.0) then r0 < r1
            else r0 <= r1 * oneMinusXi
          end

      (* Collect candidate (start, end) intervals ordered innermost-first. *)
      val sda = ref ([] : (int * int * real) list) (* (startIdx, endIdx, mib) *)
      val clustersRev = ref ([] : (int * int) list)

      fun updateMibs (rValCur : real) : unit =
        sda := List.map (fn (s, e, mib) => (s, e, Real.max (mib, rValCur))) (!sda)

      fun filterSdas (rValCur : real) : unit =
        if not (Real.isFinite rValCur) then
          sda := List.filter (fn (_, _, mib) => Real.isFinite mib) (!sda)
        else
          let val thresh = rValCur * oneMinusXi
          in
            sda := List.filter (fn (_, _, mib) => Real.isFinite mib andalso mib <= thresh) (!sda)
          end

      fun extendSteepDown (i : int) : int =
        let
          fun lp (j, lastSteep) =
            if j + 1 >= n then lastSteep
            else if isSteepDown j then lp (j + 1, j)
            else if rVal (j + 1) > rVal j then lastSteep
            else if j - lastSteep >= minClusterSize then lastSteep
            else lp (j + 1, lastSteep)
        in
          lp (i + 1, i)
        end

      fun extendSteepUp (i : int) : int =
        let
          fun lp (j, lastSteep) =
            if j + 1 >= n then lastSteep
            else if isSteepUp j then lp (j + 1, j)
            else if rVal (j + 1) < rVal j then lastSteep
            else if j - lastSteep >= minClusterSize then lastSteep
            else lp (j + 1, lastSteep)
        in
          lp (i + 1, i)
        end

      fun walk (i : int, mibGlobal : real) : unit =
        if i >= n then ()
        else
          let
            val mibCur = Real.max (mibGlobal, rVal i)
          in
            if isSteepDown i then
              let
                val () = updateMibs mibCur
                val () = filterSdas (rVal i)
                val sEnd = extendSteepDown i
                val () = sda := (i, sEnd, 0.0) :: !sda
                val nextI = sEnd + 1
                val nextMib = if nextI < n then rVal nextI else 0.0
              in
                walk (nextI, nextMib)
              end
            else if isSteepUp i then
              let
                val () = updateMibs mibCur
                val uStart = i
                val uEnd = extendSteepUp i
                val rEnd = rVal (uEnd + 1)
                val () = filterSdas rEnd
                val () =
                  List.app (fn (sStart, sEnd, mib) =>
                    let
                      val rs = rVal sStart
                      val re = rEnd
                      val limRs = if Real.isFinite rs then rs * oneMinusXi else Real.posInf
                      val limRe = if Real.isFinite re then re * oneMinusXi else Real.posInf
                    in
                      if Real.isFinite mib andalso mib <= limRs andalso mib <= limRe then
                        let
                          val (cStart, cEnd) =
                            if Real.isFinite re andalso (not (Real.isFinite rs) orelse rs * oneMinusXi >= re) then
                              let
                                fun findStart k =
                                  if k >= sEnd then sEnd
                                  else if rVal (k + 1) > re then findStart (k + 1)
                                  else if rVal k > re then k + 1
                                  else k
                              in
                                (findStart sStart, uEnd)
                              end
                            else if Real.isFinite rs andalso (not (Real.isFinite re) orelse re * oneMinusXi >= rs) then
                              let
                                fun findEnd k =
                                  if k > uStart andalso rVal k >= rs then findEnd (k - 1)
                                  else k
                              in
                                (sStart, findEnd uEnd)
                              end
                            else (sStart, uEnd)
                          val cEndClamped = Int.min (n - 1, cEnd)
                        in
                          if cEndClamped - cStart + 1 >= minClusterSize
                             andalso cStart <= sEnd andalso uStart <= cEndClamped then
                            clustersRev := (cStart, cEndClamped) :: !clustersRev
                          else ()
                        end
                      else ()
                    end) (!sda)
                val nextI = uEnd + 1
                val nextMib = if nextI < n then rVal nextI else 0.0
              in
                walk (nextI, nextMib)
              end
            else
              walk (i + 1, mibCur)
          end

      val () = walk (0, 0.0)
      (* Assign innermost intervals first (smallest width first) without overwriting already assigned points. *)
      fun sortByWidth xs =
        let
          fun cmp ((a1, b1), (a2, b2)) = (b1 - a1) <= (b2 - a2)
          fun merge ([], ys) = ys
            | merge (xs, []) = xs
            | merge (x :: xs, y :: ys) = if cmp (x, y) then x :: merge (xs, y :: ys) else y :: merge (x :: xs, ys)
          fun ms [] = []
            | ms [x] = [x]
            | ms l = let val h = List.length l div 2 in merge (ms (List.take (l, h)), ms (List.drop (l, h))) end
        in
          ms xs
        end
      val sorted = sortByWidth (!clustersRev)
      val nextId = ref 0
      val () =
        List.app (fn (s, e) =>
          let
            fun hasUnassigned (k, cnt) =
              if k > e then cnt
              else if Array.sub (labels, Array.sub (ord, k)) = ~1 then hasUnassigned (k + 1, cnt + 1)
              else hasUnassigned (k + 1, cnt)
            val freeCnt = hasUnassigned (s, 0)
          in
            if freeCnt >= minClusterSize then
              let
                val cid = !nextId
                val () = nextId := cid + 1
                fun fill k =
                  if k > e then ()
                  else
                    let val pt = Array.sub (ord, k)
                    in
                      if Array.sub (labels, pt) = ~1 then Array.update (labels, pt, cid) else ();
                      fill (k + 1)
                    end
              in
                fill s
              end
            else ()
          end) sorted
    in
      labels
    end

  fun fitOptics (cfg : optics_config) (x : Tensor.f64) : optics_result =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkPosInt ("Optics minSamples", #minSamples cfg)
      val () =
        case #maxEps cfg of
          NONE => ()
        | SOME me => checkPosReal ("Optics maxEps", me)
      val () =
        (checkFiniteReal ("Optics xi", #xi cfg);
         if #xi cfg < 0.0 orelse #xi cfg >= 1.0 then
           MlError.fail (MlError.InvalidConfig, "Optics xi must be in [0, 1)")
         else ())
      val minCs =
        case #minClusterSize cfg of
          NONE => Int.min (n, #minSamples cfg)
        | SOME m => (checkPosInt ("Optics minClusterSize", m); m)
      val xCont = Tensor.contiguous x
      val idx = MlNeighbors.fitIndex {algo = MlNeighbors.AutoAlgo, metric = #metric cfg, leafSize = 30}
                  (MlMatrix.Dense xCont)
      val maxEpsEff = case #maxEps cfg of NONE => Real.posInf | SOME v => v
      val coreDist =
        if #minSamples cfg > n then
          RealArray.array (n, Real.posInf)
        else
          let
            val kCore = #minSamples cfg
            val {distances = kDists, ...} =
              MlNeighbors.kneighbors idx {x = MlMatrix.Dense xCont, nNeighbors = kCore}
            val kDv = Tensor.toRealVector (Tensor.contiguous kDists)
          in
            RealArray.tabulate (n, fn i =>
              if kCore <= 1 then 0.0
              else
                let val d = RealVector.sub (kDv, i * kCore + (kCore - 1))
                in if d <= maxEpsEff then d else Real.posInf end)
          end

      val nbrLists =
        case #maxEps cfg of
          SOME me =>
            let val {distances = rD, indices = rI} = MlNeighbors.radiusNeighbors idx {x = MlMatrix.Dense xCont, radius = me}
            in
              Vector.tabulate (n, fn i =>
                let
                  val dList = Tensor.toList (Vector.sub (rD, i))
                  val iList = Tensor.toList (Vector.sub (rI, i))
                in
                  ListPair.map (fn (id, d) => (Int64.toInt id, d)) (iList, dList)
                end)
            end
        | NONE =>
            let
              val () = checkQuadraticLimit ("Optics", n, 16)
              val {distances = allD, indices = allI} = MlNeighbors.kneighbors idx {x = MlMatrix.Dense xCont, nNeighbors = n}
              val dv = Tensor.toRealVector (Tensor.contiguous allD)
              val iv = Tensor.toList allI
              val iVec = Vector.fromList (List.map Int64.toInt iv)
            in
              Vector.tabulate (n, fn i =>
                List.tabulate (n, fn j =>
                  (Vector.sub (iVec, i * n + j), RealVector.sub (dv, i * n + j))))
            end

      val processed = Array.array (n, false)
      val reach = RealArray.array (n, Real.posInf)
      val pred = Array.array (n, ~1)
      val ord = Array.array (n, 0)
      val ordPos = ref 0

      (* Simple indexed min-priority queue using binary heap over (reach, idx). *)
      val heapPts = Array.array (n, 0)
      val heapPos = Array.array (n, ~1)
      val heapSize = ref 0

      fun heapBetter (a : int, b : int) : bool =
        let
          val ra = RealArray.sub (reach, a)
          val rb = RealArray.sub (reach, b)
        in
          ra < rb orelse (Real.== (ra, rb) andalso a < b)
        end

      fun heapSwap (p1 : int, p2 : int) : unit =
        let
          val u = Array.sub (heapPts, p1)
          val v = Array.sub (heapPts, p2)
        in
          Array.update (heapPts, p1, v);
          Array.update (heapPts, p2, u);
          Array.update (heapPos, v, p1);
          Array.update (heapPos, u, p2)
        end

      fun siftUp pos =
        if pos <= 0 then ()
        else
          let val par = (pos - 1) div 2
          in
            if heapBetter (Array.sub (heapPts, pos), Array.sub (heapPts, par)) then
              (heapSwap (pos, par); siftUp par)
            else ()
          end

      fun siftDown pos =
        let
          val sz = !heapSize
          val l = 2 * pos + 1
          val r = l + 1
        in
          if l >= sz then ()
          else
            let
              val bestChild =
                if r < sz andalso heapBetter (Array.sub (heapPts, r), Array.sub (heapPts, l)) then r else l
            in
              if heapBetter (Array.sub (heapPts, bestChild), Array.sub (heapPts, pos)) then
                (heapSwap (pos, bestChild); siftDown bestChild)
              else ()
            end
        end

      fun heapPushOrDecrease (u : int) : unit =
        let val p0 = Array.sub (heapPos, u)
        in
          if p0 >= 0 then siftUp p0
          else
            let val sz = !heapSize
            in
              Array.update (heapPts, sz, u);
              Array.update (heapPos, u, sz);
              heapSize := sz + 1;
              siftUp sz
            end
        end

      fun heapPop () : int =
        let
          val top = Array.sub (heapPts, 0)
          val sz1 = !heapSize - 1
        in
          heapSize := sz1;
          Array.update (heapPos, top, ~1);
          if sz1 > 0 then
            let val last = Array.sub (heapPts, sz1)
            in
              Array.update (heapPts, 0, last);
              Array.update (heapPos, last, 0);
              siftDown 0
            end
          else ();
          top
        end

      fun updateNeighbors (pPt : int) : unit =
        let val cd = RealArray.sub (coreDist, pPt)
        in
          if not (Real.isFinite cd) then ()
          else
            List.app (fn (qPt, d) =>
              if not (Array.sub (processed, qPt)) andalso d <= maxEpsEff then
                let val newR = Real.max (cd, d)
                in
                  if newR < RealArray.sub (reach, qPt) then
                    (RealArray.update (reach, qPt, newR);
                     Array.update (pred, qPt, pPt);
                     heapPushOrDecrease qPt)
                  else ()
                end
              else ()) (Vector.sub (nbrLists, pPt))
        end

      fun expandSeed (u : int) : unit =
        (Array.update (processed, u, true);
         Array.update (ord, !ordPos, u);
         ordPos := !ordPos + 1;
         updateNeighbors u;
         let
           fun popLoop () =
             if !heapSize = 0 then ()
             else
               let val q = heapPop ()
               in
                 if Array.sub (processed, q) then popLoop ()
                 else
                   (Array.update (processed, q, true);
                    Array.update (ord, !ordPos, q);
                    ordPos := !ordPos + 1;
                    updateNeighbors q;
                    popLoop ())
               end
         in
           popLoop ()
         end)

      fun outerLoop i =
        if i >= n then ()
        else (if not (Array.sub (processed, i)) then expandSeed i else (); outerLoop (i + 1))
      val () = outerLoop 0

      val labels =
        if n < 2 then Array.array (n, ~1)
        else opticsXiExtract (reach, ord, n, #xi cfg, minCs)
      val reachTensor = Tensor.fromRealVector ([n], RealArray.vector reach)
      val coreTensor = Tensor.fromRealVector ([n], RealArray.vector coreDist)
    in
      {
        labels = i64VecFromIntArray (labels, n),
        reachability = reachTensor,
        ordering = i64VecFromIntArray (ord, n),
        coreDistances = coreTensor,
        predecessor = i64VecFromIntArray (pred, n)
      }
    end

  fun opticsInfo (r : optics_result) =
    {
      labels = #labels r,
      reachability = #reachability r,
      ordering = #ordering r,
      coreDistances = #coreDistances r,
      predecessor = #predecessor r
    }

  fun opticsLabels (r : optics_result) : Tensor.i64 = #labels r

  (* ---- Union-Find & Linkage Helper Shared by HDBSCAN and Agglomerative ---- *)

  fun sortMergesAsc (merges : (int * int * real * int) list) : (int * int * real * int) list =
    let
      fun leq ((_, _, d1, i1), (_, _, d2, i2)) =
        d1 < d2 orelse (Real.== (d1, d2) andalso i1 <= i2)
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) = if leq (x, y) then x :: merge (xs, y :: ys) else y :: merge (x :: xs, ys)
      fun ms [] = []
        | ms [x] = [x]
        | ms ls = let val h = List.length ls div 2 in merge (ms (List.take (ls, h)), ms (List.drop (ls, h))) end
    in
      ms merges
    end

  fun buildSciPyLinkageFromEdges (n : int, sortedEdges : (int * int * real) list) : Tensor.f64 * int array * int array * RealArray.array * int array =
    let
      val parent = Array.tabulate (2 * n, fn i => i)
      val sz = Array.tabulate (2 * n, fn i => if i < n then 1 else 0)
      fun find x =
        let
          val p = Array.sub (parent, x)
        in
          if p = x then x
          else
            let val r = find p
            in Array.update (parent, x, r); r end
        end
      val zArr = RealArray.array ((n - 1) * 4, 0.0)
      val leftC = Array.array (Int.max (1, n - 1), 0)
      val rightC = Array.array (Int.max (1, n - 1), 0)
      val mergeDist = RealArray.array (Int.max (1, n - 1), 0.0)
      val mergeSize = Array.array (Int.max (1, n - 1), 0)

      fun step (r, []) = ()
        | step (r, (u, v, d) :: rest) =
            let
              val ru = find u
              val rv = find v
              val c1 = Int.min (ru, rv)
              val c2 = Int.max (ru, rv)
              val cnt = Array.sub (sz, c1) + Array.sub (sz, c2)
              val newId = n + r
              val base = r * 4
            in
              Array.update (parent, c1, newId);
              Array.update (parent, c2, newId);
              Array.update (sz, newId, cnt);
              Array.update (leftC, r, c1);
              Array.update (rightC, r, c2);
              RealArray.update (mergeDist, r, d);
              Array.update (mergeSize, r, cnt);
              RealArray.update (zArr, base, Real.fromInt c1);
              RealArray.update (zArr, base + 1, Real.fromInt c2);
              RealArray.update (zArr, base + 2, d);
              RealArray.update (zArr, base + 3, Real.fromInt cnt);
              step (r + 1, rest)
            end
      val () = step (0, sortedEdges)
    in
      (Tensor.fromRealVector ([Int.max (0, n - 1), 4], RealArray.vector zArr),
       leftC, rightC, mergeDist, mergeSize)
    end

  (* ---- HDBSCAN ---- *)

  fun fitHdbscan (cfg : hdbscan_config) (x : Tensor.f64) : hdbscan_model =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
      val minCs = #minClusterSize cfg
      val () = if minCs < 2 then MlError.fail (MlError.InvalidConfig, "Hdbscan minClusterSize must be >= 2") else ()
      val minS = case #minSamples cfg of NONE => minCs | SOME s => (checkPosInt ("Hdbscan minSamples", s); s)
      val () = checkNonNegReal ("Hdbscan clusterSelectionEpsilon", #clusterSelectionEpsilon cfg)
      val xCont = Tensor.contiguous x
    in
      if n < 2 then
        {
          labels = Tensor.full TensorDtype.i64 ([n], Int64.fromInt (~1)),
          probabilities = Tensor.zeros TensorDtype.f64 [n],
          outlierScores = Tensor.zeros TensorDtype.f64 [n],
          condensedTree = Vector.fromList [],
          singleLinkage = Tensor.zeros TensorDtype.f64 [0, 4]
        }
      else
        let
          val () = checkQuadraticLimit ("Hdbscan", n, 16)
          val idx = MlNeighbors.fitIndex {algo = MlNeighbors.AutoAlgo, metric = #metric cfg, leafSize = 30}
                      (MlMatrix.Dense xCont)
          val kCore = Int.min (n, minS)
          val {distances = kDists, ...} = MlNeighbors.kneighbors idx {x = MlMatrix.Dense xCont, nNeighbors = kCore}
          val kDv = Tensor.toRealVector (Tensor.contiguous kDists)
          val coreDist = RealVector.tabulate (n, fn i => RealVector.sub (kDv, i * kCore + (kCore - 1)))

          (* Full pairwise metric distances via MlNeighbors.kneighbors (for n <= 4096) or row-by-row *)
          val {distances = allD, indices = allI} = MlNeighbors.kneighbors idx {x = MlMatrix.Dense xCont, nNeighbors = n}
          val allDv = Tensor.toRealVector (Tensor.contiguous allD)
          val allIv = Tensor.toList allI
          val distMat = RealArray.array (n * n, 0.0)
          val () =
            let
              fun fill (i, j, []) = ()
                | fill (i, j, id :: rest) =
                    let
                      val jj = Int64.toInt id
                      val d = RealVector.sub (allDv, i * n + j)
                    in
                      RealArray.update (distMat, i * n + jj, d);
                      if j + 1 >= n then fill (i + 1, 0, rest)
                      else fill (i, j + 1, rest)
                    end
            in
              fill (0, 0, allIv)
            end

          fun mreach (a, b) =
            let val d = RealArray.sub (distMat, a * n + b)
            in Real.max (d, Real.max (RealVector.sub (coreDist, a), RealVector.sub (coreDist, b))) end

          (* Prim's O(n^2) MST on mutual reachability *)
          val inTree = Array.array (n, false)
          val minKey = RealArray.array (n, Real.posInf)
          val bestFrom = Array.array (n, 0)
          val mstEdges = ref ([] : (int * int * real) list)
          val () =
            let
              val () = Array.update (inTree, 0, true)
              fun initV v =
                if v >= n then ()
                else (RealArray.update (minKey, v, mreach (0, v)); Array.update (bestFrom, v, 0); initV (v + 1))
              val () = initV 1
              fun primStep cnt =
                if cnt >= n - 1 then ()
                else
                  let
                    fun findMin (v, bV, bW) =
                      if v >= n then (bV, bW)
                      else if Array.sub (inTree, v) then findMin (v + 1, bV, bW)
                      else
                        let val w = RealArray.sub (minKey, v)
                        in if bV < 0 orelse w < bW then findMin (v + 1, v, w) else findMin (v + 1, bV, bW) end
                    val (u, w) = findMin (0, ~1, Real.posInf)
                    val () = Array.update (inTree, u, true)
                    val () = mstEdges := (Array.sub (bestFrom, u), u, w) :: !mstEdges
                    fun relax v =
                      if v >= n then ()
                      else if Array.sub (inTree, v) then relax (v + 1)
                      else
                        let val d = mreach (u, v)
                        in
                          if d < RealArray.sub (minKey, v) then
                            (RealArray.update (minKey, v, d); Array.update (bestFrom, v, u))
                          else ();
                          relax (v + 1)
                        end
                  in
                    relax 0;
                    primStep (cnt + 1)
                  end
            in
              primStep 0
            end

          val indexedEdges =
            let
              fun addIdx ([], _, acc) = List.rev acc
                | addIdx ((u, v, d) :: rest, i, acc) = addIdx (rest, i + 1, (u, v, d, i) :: acc)
            in
              addIdx (!mstEdges, 0, [])
            end
          val sortedMst = List.map (fn (u, v, d, _) => (u, v, d)) (sortMergesAsc indexedEdges)
          val (linkageTensor, leftC, rightC, mergeDist, mergeSize) =
            buildSciPyLinkageFromEdges (n, sortedMst)

          fun nodeSize u = if u < n then 1 else Array.sub (mergeSize, u - n)
          fun collectLeaves (u, acc) =
            if u < n then u :: acc
            else
              let val r = u - n
              in collectLeaves (Array.sub (leftC, r), collectLeaves (Array.sub (rightC, r), acc)) end

          (* Build condensed tree top-down from root (2n - 2). *)
          val nextCid = ref (n + 1)
          val condRev = ref ([] : condensed_node list)
          val maxLambdaCap = 1.0e12
          fun distToLambda d = if d <= 1.0e~12 then maxLambdaCap else 1.0 / d

          fun condense (node : int, curCid : int) : unit =
            if node < n then
              condRev := {parent = curCid, child = node, lambdaVal = maxLambdaCap, childSize = 1} :: !condRev
            else
              let
                val r = node - n
                val lc = Array.sub (leftC, r)
                val rc = Array.sub (rightC, r)
                val ls = nodeSize lc
                val rs = nodeSize rc
                val lam = distToLambda (RealArray.sub (mergeDist, r))
              in
                if ls >= minCs andalso rs >= minCs then
                  let
                    val lCid = !nextCid
                    val rCid = lCid + 1
                    val () = nextCid := rCid + 1
                  in
                    condRev := {parent = curCid, child = lCid, lambdaVal = lam, childSize = ls} ::
                               {parent = curCid, child = rCid, lambdaVal = lam, childSize = rs} :: !condRev;
                    condense (lc, lCid);
                    condense (rc, rCid)
                  end
                else if ls < minCs andalso rs >= minCs then
                  let val leaves = collectLeaves (lc, [])
                  in
                    List.app (fn lf =>
                      condRev := {parent = curCid, child = lf, lambdaVal = lam, childSize = 1} :: !condRev) leaves;
                    condense (rc, curCid)
                  end
                else if rs < minCs andalso ls >= minCs then
                  let val leaves = collectLeaves (rc, [])
                  in
                    List.app (fn lf =>
                      condRev := {parent = curCid, child = lf, lambdaVal = lam, childSize = 1} :: !condRev) leaves;
                    condense (lc, curCid)
                  end
                else
                  let
                    val leavesL = collectLeaves (lc, [])
                    val leavesR = collectLeaves (rc, [])
                  in
                    List.app (fn lf =>
                      condRev := {parent = curCid, child = lf, lambdaVal = lam, childSize = 1} :: !condRev) leavesL;
                    List.app (fn lf =>
                      condRev := {parent = curCid, child = lf, lambdaVal = lam, childSize = 1} :: !condRev) leavesR
                  end
              end

          val rootCid = n
          val () = condense (2 * n - 2, rootCid)
          val condNodes = Vector.fromList (List.rev (!condRev))
          val numCids = !nextCid - n
          fun cidToIdx cid = cid - n

          (* Compute cluster birth lambda, stability, children, and point fall-out info *)
          val birthLam = RealArray.array (numCids, 0.0)
          val stabArr = RealArray.array (numCids, 0.0)
          val maxLamArr = RealArray.array (numCids, 0.0)
          val childCids = Array.array (numCids, [] : int list)
          val pointBirthParent = Array.array (n, rootCid)
          val pointLam = RealArray.array (n, 0.0)

          val () =
            Vector.app (fn {parent, child, lambdaVal, childSize} =>
              let val pIdx = cidToIdx parent
              in
                if child >= n then
                  let val cIdx = cidToIdx child
                  in
                    RealArray.update (birthLam, cIdx, lambdaVal);
                    Array.update (childCids, pIdx, child :: Array.sub (childCids, pIdx))
                  end
                else
                  (Array.update (pointBirthParent, child, parent);
                   RealArray.update (pointLam, child, lambdaVal));
                if lambdaVal > RealArray.sub (maxLamArr, pIdx) then
                  RealArray.update (maxLamArr, pIdx, lambdaVal)
                else ()
              end) condNodes

          (* Propagate stability and subtree maxLambda bottom-up *)
          val () =
            Vector.app (fn {parent, child, lambdaVal, childSize} =>
              let
                val pIdx = cidToIdx parent
                val pBirth = RealArray.sub (birthLam, pIdx)
                val contrib = (lambdaVal - pBirth) * Real.fromInt childSize
              in
                RealArray.update (stabArr, pIdx, RealArray.sub (stabArr, pIdx) + contrib)
              end) condNodes

          (* Bottom-up subtree maxLam for GLOSH *)
          val subtreeMaxLam = RealArray.array (numCids, 0.0)
          val () =
            let
              fun bu i =
                if i < 0 then ()
                else
                  let
                    val mx0 = RealArray.sub (maxLamArr, i)
                    val mx = List.foldl (fn (cCid, acc) =>
                      Real.max (acc, RealArray.sub (subtreeMaxLam, cidToIdx cCid))) mx0 (Array.sub (childCids, i))
                  in
                    RealArray.update (subtreeMaxLam, i, mx);
                    bu (i - 1)
                  end
            in
              bu (numCids - 1)
            end

          (* GLOSH outlier scores *)
          val gloshArr = RealArray.tabulate (n, fn pt =>
            let
              val cid = Array.sub (pointBirthParent, pt)
              val lMax = RealArray.sub (subtreeMaxLam, cidToIdx cid)
              val lPt = RealArray.sub (pointLam, pt)
            in
              if lMax <= 0.0 orelse lPt >= lMax then 0.0
              else
                let val sc = (lMax - lPt) / lMax
                in if sc < 0.0 then 0.0 else if sc > 1.0 then 1.0 else sc end
            end)

          (* Cluster selection *)
          val allowRoot = #allowSingleCluster cfg andalso n >= minCs
          val isSelected = Array.array (numCids, false)
          val totalStab = RealArray.array (numCids, 0.0)
          fun deselectTree cCid =
            let val ci = cidToIdx cCid
            in
              Array.update (isSelected, ci, false);
              List.app deselectTree (Array.sub (childCids, ci))
            end
          val () =
            case #clusterSelection cfg of
              LeafSelect =>
                let
                  fun mark i =
                    if i >= numCids then ()
                    else
                      (if List.null (Array.sub (childCids, i)) then
                         (if i <> 0 orelse allowRoot then Array.update (isSelected, i, true) else ())
                       else ();
                       mark (i + 1))
                in
                  mark 0
                end
            | EomSelect =>
                let
                  fun bu i =
                    if i < 0 then ()
                    else
                      let
                        val children = Array.sub (childCids, i)
                        val myStab = RealArray.sub (stabArr, i)
                      in
                        if List.null children then
                          (RealArray.update (totalStab, i, myStab);
                           if i <> 0 orelse allowRoot then Array.update (isSelected, i, true) else ())
                        else
                          let
                            val childSum = List.foldl (fn (cCid, acc) => acc + RealArray.sub (totalStab, cidToIdx cCid)) 0.0 children
                          in
                            if myStab > childSum andalso (i <> 0 orelse allowRoot) then
                              (RealArray.update (totalStab, i, myStab);
                               Array.update (isSelected, i, true);
                               List.app deselectTree children)
                            else
                              RealArray.update (totalStab, i, childSum)
                          end;
                        bu (i - 1)
                      end
                in
                  bu (numCids - 1)
                end

          (* Optional clusterSelectionEpsilon merge (bottom-up so nested subclusters collapse transitively) *)
          val epsSel = #clusterSelectionEpsilon cfg
          val () =
            if epsSel > 0.0 then
              let
                val lamThresh = 1.0 / epsSel
                fun hasSelectedSubtree cCid =
                  let val ci = cidToIdx cCid
                  in Array.sub (isSelected, ci) orelse List.exists hasSelectedSubtree (Array.sub (childCids, ci)) end
                fun mergeEps i =
                  if i < 0 then ()
                  else
                    let
                      val children = Array.sub (childCids, i)
                    in
                      if not (List.null children) andalso (i <> 0 orelse allowRoot) then
                        let
                          val anySubSelected = List.exists hasSelectedSubtree children
                          val minChildBirth =
                            List.foldl (fn (cCid, acc) => Real.min (acc, RealArray.sub (birthLam, cidToIdx cCid)))
                              Real.posInf children
                        in
                          if anySubSelected andalso minChildBirth > lamThresh then
                            (Array.update (isSelected, i, true);
                             List.app deselectTree children)
                          else ()
                        end
                      else ();
                      mergeEps (i - 1)
                    end
              in
                mergeEps (numCids - 1)
              end
            else ()

          (* Map every condensed cluster cid to its selected ancestor cluster ID (0..K-1) or ~1 *)
          val cidClusterLabel = Array.array (numCids, ~1)
          val selectedClusterMaxLam = RealArray.array (numCids, 0.0)
          val numSelected =
            let
              val nextLbl = ref 0
              fun topDown (cid : int, activeLbl : int) : unit =
                let
                  val ci = cidToIdx cid
                  val lbl =
                    if Array.sub (isSelected, ci) then
                      let val l = !nextLbl
                      in nextLbl := l + 1; RealArray.update (selectedClusterMaxLam, l, RealArray.sub (subtreeMaxLam, ci)); l end
                    else activeLbl
                in
                  Array.update (cidClusterLabel, ci, lbl);
                  List.app (fn cCid => topDown (cCid, lbl)) (Array.sub (childCids, ci))
                end
            in
              topDown (rootCid, ~1);
              !nextLbl
            end

          (* If point falls out at parent cid, find nearest ancestor with a selected label *)
          val labels = Array.array (n, ~1)
          val probs = RealArray.array (n, 0.0)
          val () =
            let
              fun assignPt pt =
                if pt >= n then ()
                else
                  let
                    val pCid = Array.sub (pointBirthParent, pt)
                    val lbl = Array.sub (cidClusterLabel, cidToIdx pCid)
                    val _ = numSelected
                  in
                    Array.update (labels, pt, lbl);
                    if lbl >= 0 then
                      let
                        val mLam = RealArray.sub (selectedClusterMaxLam, lbl)
                        val pLam = RealArray.sub (pointLam, pt)
                        val pr = if mLam <= 0.0 then 1.0 else Real.min (1.0, pLam / mLam)
                      in
                        RealArray.update (probs, pt, pr)
                      end
                    else ();
                    assignPt (pt + 1)
                  end
            in
              assignPt 0
            end
        in
          {
            labels = i64VecFromIntArray (labels, n),
            probabilities = Tensor.fromRealVector ([n], RealArray.vector probs),
            outlierScores = Tensor.fromRealVector ([n], RealArray.vector gloshArr),
            condensedTree = condNodes,
            singleLinkage = linkageTensor
          }
        end
    end

  fun hdbscanLabels (m : hdbscan_model) : Tensor.i64 = #labels m
  fun hdbscanProbabilities (m : hdbscan_model) : Tensor.f64 = #probabilities m
  fun outlierScores (m : hdbscan_model) : Tensor.f64 = #outlierScores m
  fun condensedTree (m : hdbscan_model) : condensed_node vector = #condensedTree m
  fun hdbscanSingleLinkage (m : hdbscan_model) : Tensor.f64 = #singleLinkage m

  (* ---- 4. Agglomerative Clustering (O(n^2) Benzecri NN-Chain) & cutTree ---- *)

  fun cutTree (linkage : Tensor.f64, k : int) : Tensor.i64 =
    let
      val (rows, cols) =
        case Tensor.shape linkage of
          [r, c] => (r, c)
        | _ => MlError.fail (MlError.ShapeMismatch, "cutTree: linkage matrix must be rank-2")
      val () =
        if cols <> 4 then
          MlError.fail (MlError.ShapeMismatch, "cutTree: linkage matrix must have 4 columns")
        else ()
      val n = rows + 1
      val () =
        if rows > #maxSamples MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "cutTree: linkage row count exceeds maxSamples")
        else if k < 1 orelse k > n then
          MlError.fail (MlError.InvalidInput, "cutTree: k must be in [1, nSamples]")
        else ()
    in
      if rows = 0 then Tensor.zeros TensorDtype.i64 [1]
      else
        let
          val _ = MlMatrix.validateDense2d {allowNaN = false} linkage
          val zv = Tensor.toRealVector (Tensor.contiguous linkage)
          val parent = Array.tabulate (2 * n, fn i => i)
          fun find x =
            let val p = Array.sub (parent, x)
            in if p = x then x else let val r = find p in Array.update (parent, x, r); r end end
          val nMerges = n - k
          fun doMerge r =
            if r >= nMerges then ()
            else
              let
                val base = r * 4
                val c1 = Real.round (RealVector.sub (zv, base))
                val c2 = Real.round (RealVector.sub (zv, base + 1))
                val newId = n + r
              in
                if c1 < 0 orelse c1 >= newId orelse c2 < 0 orelse c2 >= newId orelse c1 = c2 then
                  MlError.fail (MlError.InvalidInput, "cutTree: invalid cluster indices in linkage matrix")
                else
                  (Array.update (parent, find c1, newId);
                   Array.update (parent, find c2, newId);
                   doMerge (r + 1))
              end
          val () = doMerge 0
          val rootMap = Array.array (2 * n, ~1)
          val nextLbl = ref 0
          val labels = Array.array (n, 0)
          val () =
            let
              fun assign i =
                if i >= n then ()
                else
                  let
                    val r = find i
                    val lbl =
                      case Array.sub (rootMap, r) of
                        ~1 => let val l = !nextLbl in nextLbl := l + 1; Array.update (rootMap, r, l); l end
                      | l => l
                  in
                    Array.update (labels, i, lbl);
                    assign (i + 1)
                  end
            in
              assign 0
            end
        in
          i64VecFromIntArray (labels, n)
        end
    end

  fun fitAgglomerative (cfg : agglomerative_config) (x : Tensor.f64) : agglomerative_model =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = validateDistMetric (#metric cfg)
      val () =
        case (#nClusters cfg, #distanceThreshold cfg) of
          (SOME k, NONE) =>
            (checkClusterLimit ("Agglomerative nClusters", k);
             if k > n then
               MlError.fail (MlError.InvalidInput, "Agglomerative nClusters exceeds nSamples")
             else ())
        | (NONE, SOME t) => checkNonNegReal ("Agglomerative distanceThreshold", t)
        | _ =>
            MlError.fail (MlError.InvalidConfig,
              "AgglomerativeClustering requires exactly one of nClusters or distanceThreshold")
      val () =
        case (#linkage cfg, #metric cfg) of
          (WardLinkage, Tensor.DistEuclidean) => ()
        | (WardLinkage, _) =>
            MlError.fail (MlError.InvalidConfig, "WardLinkage requires Tensor.DistEuclidean metric")
        | _ => ()
      val xCont = Tensor.contiguous x
    in
      if n = 1 then
        {
          labels = Tensor.zeros TensorDtype.i64 [1],
          linkage = Tensor.zeros TensorDtype.f64 [0, 4]
        }
      else
        let
          val () = checkQuadraticLimit ("Agglomerative", n, 16)
          val dMat = Tensor.pdist (#metric cfg) xCont
          val dv = Tensor.toRealVector (Tensor.contiguous dMat)
          (* Active cluster distance matrix stored over original representative indices 0..n-1 *)
          val dArr = RealArray.array (n * n, 0.0)
          val () = RealArray.copyVec {src = dv, dst = dArr, di = 0}
          val active = Array.array (n, true)
          val sizes = Array.array (n, 1)
          val chain = Array.array (n + 2, 0)
          val chainLen = ref 0
          val rawMerges = ref ([] : (int * int * real * int) list)

          fun getD (a, b) = RealArray.sub (dArr, a * n + b)
          fun setD (a, b, v) = (RealArray.update (dArr, a * n + b, v); RealArray.update (dArr, b * n + a, v))

          fun updateDist (a : int, b : int, na : int, nb : int, dab : real, c : int) : real =
            let
              val dac = getD (a, c)
              val dbc = getD (b, c)
            in
              case #linkage cfg of
                SingleLinkage => Real.min (dac, dbc)
              | CompleteLinkage => Real.max (dac, dbc)
              | AverageLinkage =>
                  (Real.fromInt na * dac + Real.fromInt nb * dbc) / Real.fromInt (na + nb)
              | WardLinkage =>
                  let
                    val nc = Array.sub (sizes, c)
                    val fna = Real.fromInt na
                    val fnb = Real.fromInt nb
                    val fnc = Real.fromInt nc
                    val den = fna + fnb + fnc
                    val mx = Real.max (dac, Real.max (dbc, dab))
                  in
                    if mx <= 0.0 then 0.0
                    else if not (Real.isFinite mx) then Real.posInf
                    else
                      let
                        val rac = dac / mx
                        val rbc = dbc / mx
                        val rab = dab / mx
                        val num = (fna + fnc) * rac * rac + (fnb + fnc) * rbc * rbc - fnc * rab * rab
                      in
                        mx * Math.sqrt (Real.max (0.0, num / den))
                      end
                  end
            end

          fun findNextActive start =
            if start >= n then ~1
            else if Array.sub (active, start) then start
            else findNextActive (start + 1)

          fun nnChain (step : int) : unit =
            if step >= n - 1 then ()
            else
              let
                val () =
                  if !chainLen = 0 then
                    (Array.update (chain, 0, findNextActive 0); chainLen := 1)
                  else ()
                fun advance () =
                  let
                    val top = Array.sub (chain, !chainLen - 1)
                    val prev = if !chainLen >= 2 then Array.sub (chain, !chainLen - 2) else ~1
                    fun bestNbr (c, bC, bD) =
                      if c >= n then (bC, bD)
                      else if c = top orelse not (Array.sub (active, c)) then bestNbr (c + 1, bC, bD)
                      else
                        let val d = getD (top, c)
                        in
                          (* Prefer prev on tie so reciprocal pair terminates immediately *)
                          if bC < 0 orelse d < bD orelse (Real.== (d, bD) andalso c = prev) then
                            bestNbr (c + 1, c, d)
                          else
                            bestNbr (c + 1, bC, bD)
                        end
                    val (y, dxy) = bestNbr (0, ~1, Real.posInf)
                  in
                    if y = prev then
                      let
                        val a = Int.min (top, y)
                        val b = Int.max (top, y)
                        val na = Array.sub (sizes, a)
                        val nb = Array.sub (sizes, b)
                        val () = chainLen := !chainLen - 2
                        val () = rawMerges := (a, b, dxy, step) :: !rawMerges
                        fun updAll c =
                          if c >= n then ()
                          else
                            (if c <> a andalso c <> b andalso Array.sub (active, c) then
                               setD (a, c, Real.max (dxy, updateDist (a, b, na, nb, dxy, c)))
                             else ();
                             updAll (c + 1))
                      in
                        updAll 0;
                        Array.update (active, b, false);
                        Array.update (sizes, a, na + nb)
                      end
                    else
                      (Array.update (chain, !chainLen, y);
                       chainLen := !chainLen + 1;
                       advance ())
                  end
              in
                advance ();
                nnChain (step + 1)
              end

          val () = nnChain 0
          val sorted = sortMergesAsc (!rawMerges)
          val sortedPairs = List.map (fn (a, b, d, _) => (a, b, d)) sorted
          val (linkageTensor, _, _, mergeDists, _) = buildSciPyLinkageFromEdges (n, sortedPairs)
          val kCut =
            case (#nClusters cfg, #distanceThreshold cfg) of
              (SOME k, NONE) => k
            | (NONE, SOME thresh) =>
                let
                  fun countAbove (r, acc) =
                    if r >= n - 1 then acc
                    else if RealArray.sub (mergeDists, r) >= thresh then countAbove (r + 1, acc + 1)
                    else countAbove (r + 1, acc)
                in
                  Int.min (n, 1 + countAbove (0, 0))
                end
            | _ => 2
          val labels = cutTree (linkageTensor, kCut)
        in
          {labels = labels, linkage = linkageTensor}
        end
    end

  fun agglomerativeLabels (m : agglomerative_model) : Tensor.i64 = #labels m
  fun agglomerativeLinkage (m : agglomerative_model) : Tensor.f64 = #linkage m

  (* ---- 5. Gaussian Mixture & Variational Bayesian GMM ---- *)

  fun countGmmParams (k : int, p : int, ct : cov_type) : int =
    let
      val covParams =
        case ct of
          FullCov => k * p * (p + 1) div 2
        | TiedCov => p * (p + 1) div 2
        | DiagCov => k * p
        | SphericalCov => k
    in
      (k - 1) + k * p + covParams
    end

  fun computePrecChol (covs : Tensor.f64, ct : cov_type, k : int, p : int) : Tensor.f64 * RealVector.vector =
    case ct of
      FullCov =>
        let
          val cv = Tensor.toRealVector (Tensor.contiguous covs)
          val precArr = RealArray.array (k * p * p, 0.0)
          val ldArr = RealArray.array (k, 0.0)
          val eyeP = Tensor.identity TensorDtype.f64 p
          fun doComp j =
            if j >= k then ()
            else
              let
                val slice = RealVector.tabulate (p * p, fn idx => RealVector.sub (cv, j * p * p + idx))
                val mat = Tensor.fromRealVector ([p, p], slice)
                val cholL = Lapack.cholesky {uplo = Lapack.Lower} mat
                  handle TensorError.TensorError _ =>
                    MlError.fail (MlError.SingularCovariance, "GMM covariance matrix is not positive definite")
                val invL = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (cholL, eyeP)
                val precChol = Tensor.transpose invL (* L^{-T}, so ||(x - mu) @ precChol||^2 = (x - mu)^T Sigma^-1 (x - mu) *)
                val lv = Tensor.toRealVector (Tensor.contiguous cholL)
                val pv = Tensor.toRealVector (Tensor.contiguous precChol)
                fun logDet (i, acc) =
                  if i >= p then acc
                  else
                    let val diag = RealVector.sub (lv, i * p + i)
                    in
                      if diag <= 0.0 then MlError.fail (MlError.SingularCovariance, "GMM non-positive Cholesky diagonal")
                      else logDet (i + 1, acc + Math.ln diag)
                    end
                val ld = ~ (logDet (0, 0.0))
                val off = j * p * p
                fun cp i = if i >= p * p then () else (RealArray.update (precArr, off + i, RealVector.sub (pv, i)); cp (i + 1))
              in
                cp 0;
                RealArray.update (ldArr, j, ld);
                doComp (j + 1)
              end
          val () = doComp 0
        in
          (Tensor.fromRealVector ([k, p, p], RealArray.vector precArr), RealArray.vector ldArr)
        end
    | TiedCov =>
        let
          val eyeP = Tensor.identity TensorDtype.f64 p
          val cholL = Lapack.cholesky {uplo = Lapack.Lower} (Tensor.contiguous covs)
            handle TensorError.TensorError _ =>
              MlError.fail (MlError.SingularCovariance, "GMM tied covariance matrix is not positive definite")
          val invL = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (cholL, eyeP)
          val precChol = Tensor.transpose invL
          val lv = Tensor.toRealVector (Tensor.contiguous cholL)
          fun logDet (i, acc) =
            if i >= p then acc
            else
              let val d = RealVector.sub (lv, i * p + i)
              in if d <= 0.0 then MlError.fail (MlError.SingularCovariance, "GMM non-positive Cholesky diagonal") else logDet (i + 1, acc + Math.ln d) end
          val ld = ~ (logDet (0, 0.0))
        in
          (Tensor.contiguous precChol, RealVector.tabulate (k, fn _ => ld))
        end
    | DiagCov =>
        let
          val cv = Tensor.toRealVector (Tensor.contiguous covs)
          val precArr = RealArray.array (k * p, 0.0)
          val ldArr = RealArray.array (k, 0.0)
          fun doComp j =
            if j >= k then ()
            else
              let
                val off = j * p
                fun lp (c, ldAcc) =
                  if c >= p then ldAcc
                  else
                    let val v = RealVector.sub (cv, off + c)
                    in
                      if v <= 0.0 then MlError.fail (MlError.SingularCovariance, "GMM diagonal variance must be > 0")
                      else
                        (RealArray.update (precArr, off + c, 1.0 / Math.sqrt v);
                         lp (c + 1, ldAcc - 0.5 * Math.ln v))
                    end
              in
                RealArray.update (ldArr, j, lp (0, 0.0));
                doComp (j + 1)
              end
          val () = doComp 0
        in
          (Tensor.fromRealVector ([k, p], RealArray.vector precArr), RealArray.vector ldArr)
        end
    | SphericalCov =>
        let
          val cv = Tensor.toRealVector (Tensor.contiguous covs)
          val precArr = RealArray.array (k, 0.0)
          val ldArr = RealArray.array (k, 0.0)
          val fp = Real.fromInt p
          fun doComp j =
            if j >= k then ()
            else
              let val v = RealVector.sub (cv, j)
              in
                if v <= 0.0 then MlError.fail (MlError.SingularCovariance, "GMM spherical variance must be > 0")
                else
                  (RealArray.update (precArr, j, 1.0 / Math.sqrt v);
                   RealArray.update (ldArr, j, ~0.5 * fp * Math.ln v);
                   doComp (j + 1))
              end
          val () = doComp 0
        in
          (Tensor.fromRealVector ([k], RealArray.vector precArr), RealArray.vector ldArr)
        end

  fun estimateLogGaussianProb (xv : RealVector.vector, n : int, p : int, k : int,
                               means : Tensor.f64, precChol : Tensor.f64,
                               logDetChol : RealVector.vector, ct : cov_type) : RealArray.array =
    let
      val mv = Tensor.toRealVector (Tensor.contiguous means)
      val pv = Tensor.toRealVector (Tensor.contiguous precChol)
      val out = RealArray.array (n * k, 0.0)
      val cnst = ~0.5 * Real.fromInt p * log2Pi
    in
      case ct of
        FullCov =>
          let
            val diffArr = RealArray.array (p, 0.0)
            fun loopN i =
              if i >= n then ()
              else
                let
                  val xOff = i * p
                  fun loopK j =
                    if j >= k then ()
                    else
                      let
                        val mOff = j * p
                        val pOff = j * p * p
                        fun mkDiff c =
                          if c >= p then ()
                          else (RealArray.update (diffArr, c, RealVector.sub (xv, xOff + c) - RealVector.sub (mv, mOff + c));
                                mkDiff (c + 1))
                        val () = mkDiff 0
                        (* y = diff @ precChol_j (upper triangular) -> y_c = sum_{r <= c} diff_r * precChol[r, c] *)
                        fun quad (c, acc) =
                          if c >= p then acc
                          else
                            let
                              fun dotR (r, s) =
                                if r > c then s
                                else dotR (r + 1, s + RealArray.sub (diffArr, r) * RealVector.sub (pv, pOff + r * p + c))
                              val yc = dotR (0, 0.0)
                            in
                              quad (c + 1, acc + yc * yc)
                            end
                        val lp = cnst - 0.5 * quad (0, 0.0) + RealVector.sub (logDetChol, j)
                      in
                        RealArray.update (out, i * k + j, lp);
                        loopK (j + 1)
                      end
                in
                  loopK 0;
                  loopN (i + 1)
                end
          in
            loopN 0;
            out
          end
      | TiedCov =>
          let
            val diffArr = RealArray.array (p, 0.0)
            fun loopN i =
              if i >= n then ()
              else
                let
                  val xOff = i * p
                  fun loopK j =
                    if j >= k then ()
                    else
                      let
                        val mOff = j * p
                        fun mkDiff c =
                          if c >= p then ()
                          else (RealArray.update (diffArr, c, RealVector.sub (xv, xOff + c) - RealVector.sub (mv, mOff + c));
                                mkDiff (c + 1))
                        val () = mkDiff 0
                        fun quad (c, acc) =
                          if c >= p then acc
                          else
                            let
                              fun dotR (r, s) =
                                if r > c then s
                                else dotR (r + 1, s + RealArray.sub (diffArr, r) * RealVector.sub (pv, r * p + c))
                              val yc = dotR (0, 0.0)
                            in
                              quad (c + 1, acc + yc * yc)
                            end
                        val lp = cnst - 0.5 * quad (0, 0.0) + RealVector.sub (logDetChol, j)
                      in
                        RealArray.update (out, i * k + j, lp);
                        loopK (j + 1)
                      end
                in
                  loopK 0;
                  loopN (i + 1)
                end
          in
            loopN 0;
            out
          end
      | DiagCov =>
          let
            fun loopN i =
              if i >= n then ()
              else
                let
                  val xOff = i * p
                  fun loopK j =
                    if j >= k then ()
                    else
                      let
                        val mOff = j * p
                        fun quad (c, acc) =
                          if c >= p then acc
                          else
                            let val y = (RealVector.sub (xv, xOff + c) - RealVector.sub (mv, mOff + c)) * RealVector.sub (pv, mOff + c)
                            in quad (c + 1, acc + y * y) end
                        val lp = cnst - 0.5 * quad (0, 0.0) + RealVector.sub (logDetChol, j)
                      in
                        RealArray.update (out, i * k + j, lp);
                        loopK (j + 1)
                      end
                in
                  loopK 0;
                  loopN (i + 1)
                end
          in
            loopN 0;
            out
          end
      | SphericalCov =>
          let
            fun loopN i =
              if i >= n then ()
              else
                let
                  val xOff = i * p
                  fun loopK j =
                    if j >= k then ()
                    else
                      let
                        val mOff = j * p
                        val pc = RealVector.sub (pv, j)
                        fun quad (c, acc) =
                          if c >= p then acc
                          else
                            let val d = RealVector.sub (xv, xOff + c) - RealVector.sub (mv, mOff + c)
                            in quad (c + 1, acc + d * d) end
                        val lp = cnst - 0.5 * pc * pc * quad (0, 0.0) + RealVector.sub (logDetChol, j)
                      in
                        RealArray.update (out, i * k + j, lp);
                        loopK (j + 1)
                      end
                in
                  loopK 0;
                  loopN (i + 1)
                end
          in
            loopN 0;
            out
          end
    end

  fun gmmEStepCore (logGauss : RealArray.array, logWeights : RealVector.vector, n : int, k : int)
      : RealArray.array * RealArray.array * real =
    let
      val logResp = RealArray.array (n * k, 0.0)
      val logProbs = RealArray.array (n, 0.0)
      fun rowLp (i, sumLse) =
        if i >= n then sumLse / Real.fromInt n
        else
          let
            val rowOff = i * k
            fun findMx (j, mx) =
              if j >= k then mx
              else
                let val v = RealArray.sub (logGauss, rowOff + j) + RealVector.sub (logWeights, j)
                in RealArray.update (logResp, rowOff + j, v); findMx (j + 1, Real.max (mx, v)) end
            val mx = findMx (0, Real.negInf)
            val lse =
              if not (Real.isFinite mx) then mx
              else
                let
                  fun sumExp (j, acc) =
                    if j >= k then acc
                    else sumExp (j + 1, acc + Math.exp (RealArray.sub (logResp, rowOff + j) - mx))
                in
                  mx + Math.ln (sumExp (0, 0.0))
                end
            val logUnif = ~ (Math.ln (Real.fromInt k))
            fun normJ j =
              if j >= k then ()
              else
                let
                  val v =
                    if not (Real.isFinite lse) then logUnif
                    else RealArray.sub (logResp, rowOff + j) - lse
                in
                  RealArray.update (logResp, rowOff + j, v);
                  normJ (j + 1)
                end
          in
            RealArray.update (logProbs, i, lse);
            normJ 0;
            rowLp (i + 1, sumLse + lse)
          end
      val meanLl = rowLp (0, 0.0)
    in
      (logProbs, logResp, meanLl)
    end

  fun gmmMStep (xv : RealVector.vector, n : int, p : int, k : int, ct : cov_type, regCovar : real,
                resp : RealArray.array) : Tensor.f64 * Tensor.f64 * Tensor.f64 * RealVector.vector =
    let
      val nkArr = RealArray.array (k, 0.0)
      val meansArr = RealArray.array (k * p, 0.0)
      val () =
        let
          fun lpN i =
            if i >= n then ()
            else
              let
                val rOff = i * k
                val xOff = i * p
                fun lpK j =
                  if j >= k then ()
                  else
                    let
                      val r = RealArray.sub (resp, rOff + j)
                      val mOff = j * p
                      fun lpC c =
                        if c >= p then ()
                        else (RealArray.update (meansArr, mOff + c, RealArray.sub (meansArr, mOff + c) + r * RealVector.sub (xv, xOff + c));
                              lpC (c + 1))
                    in
                      RealArray.update (nkArr, j, RealArray.sub (nkArr, j) + r);
                      lpC 0;
                      lpK (j + 1)
                    end
              in
                lpK 0;
                lpN (i + 1)
              end
        in
          lpN 0
        end
      val epsNk = 1.0e~10
      val () =
        let
          fun normK j =
            if j >= k then ()
            else
              let
                val nk = RealArray.sub (nkArr, j) + epsNk
                val mOff = j * p
                fun normC c =
                  if c >= p then ()
                  else (RealArray.update (meansArr, mOff + c, RealArray.sub (meansArr, mOff + c) / nk); normC (c + 1))
              in
                RealArray.update (nkArr, j, nk);
                normC 0;
                normK (j + 1)
              end
        in
          normK 0
        end
      val fnN = Real.fromInt n
      val nkSum = RealArray.foldl op+ 0.0 nkArr
      val weights = Tensor.fromRealVector ([k], RealVector.tabulate (k, fn j => RealArray.sub (nkArr, j) / nkSum))
      val means = Tensor.fromRealVector ([k, p], RealArray.vector meansArr)

      val covs =
        case ct of
          FullCov =>
            let
              val cArr = RealArray.array (k * p * p, 0.0)
              fun lpN i =
                if i >= n then ()
                else
                  let
                    val rOff = i * k
                    val xOff = i * p
                    fun lpK j =
                      if j >= k then ()
                      else
                        let
                          val r = RealArray.sub (resp, rOff + j)
                          val mOff = j * p
                          val cOff = j * p * p
                          fun lpC1 c1 =
                            if c1 >= p then ()
                            else
                              let
                                val d1 = RealVector.sub (xv, xOff + c1) - RealArray.sub (meansArr, mOff + c1)
                                val rd1 = r * d1
                                fun lpC2 c2 =
                                  if c2 >= p then ()
                                  else
                                    let val d2 = RealVector.sub (xv, xOff + c2) - RealArray.sub (meansArr, mOff + c2)
                                    in
                                      RealArray.update (cArr, cOff + c1 * p + c2,
                                        RealArray.sub (cArr, cOff + c1 * p + c2) + rd1 * d2);
                                      lpC2 (c2 + 1)
                                    end
                              in
                                lpC2 0;
                                lpC1 (c1 + 1)
                              end
                        in
                          lpC1 0;
                          lpK (j + 1)
                        end
                  in
                    lpK 0;
                    lpN (i + 1)
                  end
              val () = lpN 0
              fun divK j =
                if j >= k then ()
                else
                  let
                    val nk = RealArray.sub (nkArr, j)
                    val cOff = j * p * p
                    fun lpC1 c1 =
                      if c1 >= p then ()
                      else
                        let
                          fun lpC2 c2 =
                            if c2 >= p then ()
                            else
                              let
                                val idx = cOff + c1 * p + c2
                                val reg = if c1 = c2 then regCovar else 0.0
                              in
                                RealArray.update (cArr, idx, RealArray.sub (cArr, idx) / nk + reg);
                                lpC2 (c2 + 1)
                              end
                        in
                          lpC2 0;
                          lpC1 (c1 + 1)
                        end
                  in
                    lpC1 0;
                    divK (j + 1)
                  end
              val () = divK 0
            in
              Tensor.fromRealVector ([k, p, p], RealArray.vector cArr)
            end
        | TiedCov =>
            let
              val cArr = RealArray.array (p * p, 0.0)
              fun lpN i =
                if i >= n then ()
                else
                  let
                    val rOff = i * k
                    val xOff = i * p
                    fun lpK j =
                      if j >= k then ()
                      else
                        let
                          val r = RealArray.sub (resp, rOff + j)
                          val mOff = j * p
                          fun lpC1 c1 =
                            if c1 >= p then ()
                            else
                              let
                                val d1 = RealVector.sub (xv, xOff + c1) - RealArray.sub (meansArr, mOff + c1)
                                val rd1 = r * d1
                                fun lpC2 c2 =
                                  if c2 >= p then ()
                                  else
                                    let val d2 = RealVector.sub (xv, xOff + c2) - RealArray.sub (meansArr, mOff + c2)
                                    in
                                      RealArray.update (cArr, c1 * p + c2,
                                        RealArray.sub (cArr, c1 * p + c2) + rd1 * d2);
                                      lpC2 (c2 + 1)
                                    end
                              in
                                lpC2 0;
                                lpC1 (c1 + 1)
                              end
                        in
                          lpC1 0;
                          lpK (j + 1)
                        end
                  in
                    lpK 0;
                    lpN (i + 1)
                  end
              val () = lpN 0
              fun divC1 c1 =
                if c1 >= p then ()
                else
                  let
                    fun divC2 c2 =
                      if c2 >= p then ()
                      else
                        let
                          val idx = c1 * p + c2
                          val reg = if c1 = c2 then regCovar else 0.0
                        in
                          RealArray.update (cArr, idx, RealArray.sub (cArr, idx) / fnN + reg);
                          divC2 (c2 + 1)
                        end
                  in
                    divC2 0;
                    divC1 (c1 + 1)
                  end
              val () = divC1 0
            in
              Tensor.fromRealVector ([p, p], RealArray.vector cArr)
            end
        | DiagCov =>
            let
              val cArr = RealArray.array (k * p, 0.0)
              fun lpN i =
                if i >= n then ()
                else
                  let
                    val rOff = i * k
                    val xOff = i * p
                    fun lpK j =
                      if j >= k then ()
                      else
                        let
                          val r = RealArray.sub (resp, rOff + j)
                          val mOff = j * p
                          fun lpC c =
                            if c >= p then ()
                            else
                              let val d = RealVector.sub (xv, xOff + c) - RealArray.sub (meansArr, mOff + c)
                              in
                                RealArray.update (cArr, mOff + c, RealArray.sub (cArr, mOff + c) + r * d * d);
                                lpC (c + 1)
                              end
                        in
                          lpC 0;
                          lpK (j + 1)
                        end
                  in
                    lpK 0;
                    lpN (i + 1)
                  end
              val () = lpN 0
              fun divK j =
                if j >= k then ()
                else
                  let
                    val nk = RealArray.sub (nkArr, j)
                    val mOff = j * p
                    fun lpC c =
                      if c >= p then ()
                      else
                        (RealArray.update (cArr, mOff + c, RealArray.sub (cArr, mOff + c) / nk + regCovar);
                         lpC (c + 1))
                  in
                    lpC 0;
                    divK (j + 1)
                  end
              val () = divK 0
            in
              Tensor.fromRealVector ([k, p], RealArray.vector cArr)
            end
        | SphericalCov =>
            let
              val cArr = RealArray.array (k, 0.0)
              val fp = Real.fromInt p
              fun lpN i =
                if i >= n then ()
                else
                  let
                    val rOff = i * k
                    val xOff = i * p
                    fun lpK j =
                      if j >= k then ()
                      else
                        let
                          val r = RealArray.sub (resp, rOff + j)
                          val mOff = j * p
                          fun lpC (c, s) =
                            if c >= p then s
                            else
                              let val d = RealVector.sub (xv, xOff + c) - RealArray.sub (meansArr, mOff + c)
                              in lpC (c + 1, s + d * d) end
                        in
                          RealArray.update (cArr, j, RealArray.sub (cArr, j) + r * lpC (0, 0.0));
                          lpK (j + 1)
                        end
                  in
                    lpK 0;
                    lpN (i + 1)
                  end
              val () = lpN 0
              fun divK j =
                if j >= k then ()
                else
                  (RealArray.update (cArr, j, RealArray.sub (cArr, j) / (RealArray.sub (nkArr, j) * fp) + regCovar);
                   divK (j + 1))
              val () = divK 0
            in
              Tensor.fromRealVector ([k], RealArray.vector cArr)
            end
    in
      (weights, means, covs, RealArray.vector nkArr)
    end

  fun fitGmm (cfg : gmm_config) (x : Tensor.f64) : gmm_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val k = #nComponents cfg
      val () = checkClusterLimit ("Gmm nComponents", k)
      val () = checkNonNegReal ("Gmm regCovar", #regCovar cfg)
      val () = checkNonNegReal ("Gmm tol", #tol cfg)
      val () = checkIterLimit ("Gmm maxIter", #maxIter cfg)
      val () = checkPosInt ("Gmm nInit", #nInit cfg)
      val () =
        if n < k then
          MlError.fail (MlError.InvalidInput, "nSamples must be >= nComponents")
        else ()
      val xCont = Tensor.contiguous x
      val xv = Tensor.toRealVector xCont
      val regEff = Real.max (#regCovar cfg, 1.0e~12)

      fun runOne (seed : Word64.word) : gmm_model =
        let
          val km = fitKMeans {
            nClusters = k, init = KMeansPlusPlus, algo = Elkan,
            nInit = 1, maxIter = 50, tol = 1.0e~4, seed = seed
          } xCont
          val lbls = Tensor.toList (#labels km)
          val initResp = RealArray.array (n * k, 0.0)
          val () =
            let
              fun fill (i, []) = ()
                | fill (i, l :: rest) =
                    (RealArray.update (initResp, i * k + Int64.toInt l, 1.0);
                     fill (i + 1, rest))
            in
              fill (0, lbls)
            end
          val (w0, m0, c0, _) = gmmMStep (xv, n, p, k, #covType cfg, regEff, initResp)
          val (pc0, ld0) = computePrecChol (c0, #covType cfg, k, p)

          fun emLoop (iter : int, w : Tensor.f64, m : Tensor.f64, c : Tensor.f64,
                      pc : Tensor.f64, ld : RealVector.vector, prevLb : real) =
            let
              val logW = RealVector.map (fn v => if v <= 0.0 then Real.negInf else Math.ln v)
                           (Tensor.toRealVector (Tensor.contiguous w))
              val lg = estimateLogGaussianProb (xv, n, p, k, m, pc, ld, #covType cfg)
              val (_, logResp, curLb) = gmmEStepCore (lg, logW, n, k)
              val change =
                if Real.isFinite curLb andalso Real.isFinite prevLb then Real.abs (curLb - prevLb)
                else Real.posInf
              val iter1 = iter + 1
            in
              if iter > 0 andalso change <= #tol cfg then
                {
                  weights = w, means = m, covariances = c, covType = #covType cfg,
                  precChol = pc, logDetChol = ld, converged = true,
                  nIter = iter1, lowerBound = curLb, nFeatures = p
                }
              else if iter1 >= #maxIter cfg then
                {
                  weights = w, means = m, covariances = c, covType = #covType cfg,
                  precChol = pc, logDetChol = ld, converged = false,
                  nIter = iter1, lowerBound = curLb, nFeatures = p
                }
              else
                let
                  val respArr = RealArray.tabulate (n * k, fn idx => Math.exp (RealArray.sub (logResp, idx)))
                  val (w1, m1, c1, _) = gmmMStep (xv, n, p, k, #covType cfg, regEff, respArr)
                  val (pc1, ld1) = computePrecChol (c1, #covType cfg, k, p)
                in
                  emLoop (iter1, w1, m1, c1, pc1, ld1, curLb)
                end
            end
        in
          emLoop (0, w0, m0, c0, pc0, ld0, Real.negInf)
        end

      fun multiInit (t : int, g : Random.gen, bestOpt : gmm_model option) : gmm_model =
        if t >= #nInit cfg then
          case bestOpt of
            SOME m => m
          | NONE => MlError.fail (MlError.InvalidConfig, "Gmm nInit must be >= 1")
        else
          let
            val (s, g') = Random.word64 g
            val m = runOne s
            val bestNext =
              case bestOpt of
                NONE => SOME m
              | SOME b => if #lowerBound m > #lowerBound b then SOME m else SOME b
          in
            multiInit (t + 1, g', bestNext)
          end
    in
      multiInit (0, Random.fromSeed (#seed cfg), NONE)
    end

  fun scoreSamplesGmm (m : gmm_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkFeatureMatch (#nFeatures m, p, "scoreSamplesGmm")
      val k = Tensor.dim (#weights m, 0)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val logW = RealVector.map (fn v => if v <= 0.0 then Real.negInf else Math.ln v)
                   (Tensor.toRealVector (Tensor.contiguous (#weights m)))
      val lg = estimateLogGaussianProb (xv, n, p, k, #means m, #precChol m, #logDetChol m, #covType m)
      val (logProbs, _, _) = gmmEStepCore (lg, logW, n, k)
    in
      Tensor.fromRealVector ([n], RealArray.vector logProbs)
    end

  fun scoreGmm (m : gmm_model) (x : Tensor.f64) : real =
    let
      val s = scoreSamplesGmm m x
      val sv = Tensor.toRealVector s
      val n = RealVector.length sv
      fun lp (i, acc) = if i >= n then acc / Real.fromInt n else lp (i + 1, acc + RealVector.sub (sv, i))
    in
      lp (0, 0.0)
    end

  fun predictProbaGmm (m : gmm_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkFeatureMatch (#nFeatures m, p, "predictProbaGmm")
      val k = Tensor.dim (#weights m, 0)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val logW = RealVector.map (fn v => if v <= 0.0 then Real.negInf else Math.ln v)
                   (Tensor.toRealVector (Tensor.contiguous (#weights m)))
      val lg = estimateLogGaussianProb (xv, n, p, k, #means m, #precChol m, #logDetChol m, #covType m)
      val (_, logResp, _) = gmmEStepCore (lg, logW, n, k)
    in
      Tensor.fromRealVector ([n, k], RealVector.tabulate (n * k, fn idx => Math.exp (RealArray.sub (logResp, idx))))
    end

  fun predictGmm (m : gmm_model) (x : Tensor.f64) : Tensor.i64 =
    Tensor.argmax {axis = SOME 1, keepdims = false} (predictProbaGmm m x)

  fun gmmBic (m : gmm_model) (x : Tensor.f64) : real =
    let
      val meanLl = scoreGmm m x
      val n = Tensor.dim (x, 0)
      val k = Tensor.dim (#weights m, 0)
      val p = #nFeatures m
      val ll = meanLl * Real.fromInt n
      val nParams = Real.fromInt (countGmmParams (k, p, #covType m))
    in
      ~2.0 * ll + nParams * Math.ln (Real.fromInt n)
    end

  fun gmmAic (m : gmm_model) (x : Tensor.f64) : real =
    let
      val meanLl = scoreGmm m x
      val n = Tensor.dim (x, 0)
      val k = Tensor.dim (#weights m, 0)
      val p = #nFeatures m
      val ll = meanLl * Real.fromInt n
      val nParams = Real.fromInt (countGmmParams (k, p, #covType m))
    in
      ~2.0 * ll + 2.0 * nParams
    end

  fun sampleGmm (m : gmm_model) ({nSamples, seed} : {nSamples : int, seed : Word64.word}) : Tensor.f64 * Tensor.i64 =
    let
      val () = checkPosInt ("sampleGmm nSamples", nSamples)
      val () =
        if nSamples > #maxSamples MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "sampleGmm nSamples exceeds maxSamples")
        else ()
      val k = Tensor.dim (#weights m, 0)
      val p = #nFeatures m
      val g0 = Random.fromSeed seed
      val (compTensor, g1) = Tensor.randChoice {n = k, k = nSamples, replace = true, weights = SOME (#weights m)} g0
      val (zTensor, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [nSamples, p] g1
      val zv = Tensor.toRealVector (Tensor.contiguous zTensor)
      val mv = Tensor.toRealVector (Tensor.contiguous (#means m))
      val cv = Tensor.toRealVector (Tensor.contiguous (#covariances m))
      val outArr = RealArray.array (nSamples * p, 0.0)
      val compList = Tensor.toList compTensor
      val cholCache =
        case #covType m of
          FullCov =>
            Vector.tabulate (k, fn j =>
              let
                val sl = RealVector.tabulate (p * p, fn idx => RealVector.sub (cv, j * p * p + idx))
                val mat = Tensor.fromRealVector ([p, p], sl)
              in
                Tensor.toRealVector (Tensor.contiguous (Lapack.cholesky {uplo = Lapack.Lower} mat))
              end)
        | TiedCov =>
            let val l = Tensor.toRealVector (Tensor.contiguous (Lapack.cholesky {uplo = Lapack.Lower} (#covariances m)))
            in Vector.tabulate (k, fn _ => l) end
        | DiagCov =>
            Vector.tabulate (k, fn j => RealVector.tabulate (p, fn c => Math.sqrt (RealVector.sub (cv, j * p + c))))
        | SphericalCov =>
            Vector.tabulate (k, fn j => RealVector.tabulate (1, fn _ => Math.sqrt (RealVector.sub (cv, j))))
      fun fillSample (_, []) = ()
        | fillSample (i, c64 :: rest) =
            let
              val j = Int64.toInt c64
              val xOff = i * p
              val mOff = j * p
              val ch = Vector.sub (cholCache, j)
              val () =
                case #covType m of
                  FullCov =>
                    let
                      fun lpR r =
                        if r >= p then ()
                        else
                          let
                            fun dot (c, s) =
                              if c > r then s
                              else dot (c + 1, s + RealVector.sub (ch, r * p + c) * RealVector.sub (zv, xOff + c))
                          in
                            RealArray.update (outArr, xOff + r, RealVector.sub (mv, mOff + r) + dot (0, 0.0));
                            lpR (r + 1)
                          end
                    in lpR 0 end
                | TiedCov =>
                    let
                      fun lpR r =
                        if r >= p then ()
                        else
                          let
                            fun dot (c, s) =
                              if c > r then s
                              else dot (c + 1, s + RealVector.sub (ch, r * p + c) * RealVector.sub (zv, xOff + c))
                          in
                            RealArray.update (outArr, xOff + r, RealVector.sub (mv, mOff + r) + dot (0, 0.0));
                            lpR (r + 1)
                          end
                    in lpR 0 end
                | DiagCov =>
                    let fun lpC c = if c >= p then () else (RealArray.update (outArr, xOff + c, RealVector.sub (mv, mOff + c) + RealVector.sub (ch, c) * RealVector.sub (zv, xOff + c)); lpC (c + 1))
                    in lpC 0 end
                | SphericalCov =>
                    let
                      val sc = RealVector.sub (ch, 0)
                      fun lpC c = if c >= p then () else (RealArray.update (outArr, xOff + c, RealVector.sub (mv, mOff + c) + sc * RealVector.sub (zv, xOff + c)); lpC (c + 1))
                    in lpC 0 end
            in
              fillSample (i + 1, rest)
            end
      val () = fillSample (0, compList)
    in
      (Tensor.fromRealVector ([nSamples, p], RealArray.vector outArr), compTensor)
    end

  fun gmmParams (m : gmm_model) =
    {
      weights = #weights m,
      means = #means m,
      covariances = #covariances m,
      covType = #covType m,
      converged = #converged m,
      nIter = #nIter m,
      lowerBound = #lowerBound m
    }

  fun fromGmmSpec ({weights, means, covariances, covType}
      : {weights : Tensor.f64, means : Tensor.f64, covariances : Tensor.f64, covType : cov_type}) : gmm_model =
    let
      val (k, p) = MlMatrix.validateDense2d {allowNaN = false} means
      val () = checkClusterLimit ("fromGmmSpec nComponents", k)
      val () =
        case Tensor.shape weights of
          [wk] => if wk <> k then MlError.fail (MlError.ShapeMismatch, "fromGmmSpec: weights length mismatch") else ()
        | _ => MlError.fail (MlError.ShapeMismatch, "fromGmmSpec: weights must be 1-D")
      val wv = Tensor.toRealVector (Tensor.contiguous weights)
      val wSum =
        let
          fun lp (j, s) =
            if j >= k then s
            else
              let val w = RealVector.sub (wv, j)
              in
                if not (Real.isFinite w) then MlError.fail (MlError.NonFiniteInput, "fromGmmSpec: non-finite weight")
                else if w < 0.0 then MlError.fail (MlError.InvalidInput, "fromGmmSpec: negative weight")
                else lp (j + 1, s + w)
              end
        in
          lp (0, 0.0)
        end
      val () = if wSum <= 0.0 then MlError.fail (MlError.InvalidInput, "fromGmmSpec: weights must have positive sum") else ()
      val normWeights = Tensor.fromRealVector ([k], RealVector.map (fn w => w / wSum) wv)
      val expectedCovShape =
        case covType of
          FullCov => [k, p, p]
        | TiedCov => [p, p]
        | DiagCov => [k, p]
        | SphericalCov => [k]
      val () =
        if Tensor.shape covariances <> expectedCovShape then
          MlError.fail (MlError.ShapeMismatch, "fromGmmSpec: covariance shape mismatch")
        else ()
      val cv = Tensor.toRealVector (Tensor.contiguous covariances)
      val () =
        let
          val total = RealVector.length cv
          fun lp i =
            if i >= total then ()
            else if not (Real.isFinite (RealVector.sub (cv, i))) then
              MlError.fail (MlError.NonFiniteInput, "fromGmmSpec: non-finite covariance entry")
            else lp (i + 1)
        in
          lp 0
        end
      val () =
        let
          fun checkSymBlock (off : int) : unit =
            let
              fun lpI i =
                if i >= p then ()
                else
                  let
                    fun lpJ j =
                      if j >= p then ()
                      else
                        let
                          val aij = RealVector.sub (cv, off + i * p + j)
                          val aji = RealVector.sub (cv, off + j * p + i)
                          val tol = 1.0e~8 * (1.0 + Real.max (Real.abs aij, Real.abs aji))
                        in
                          if Real.abs (aij - aji) > tol then
                            MlError.fail (MlError.SingularCovariance,
                              "fromGmmSpec: covariance matrix is not symmetric")
                          else lpJ (j + 1)
                        end
                  in
                    lpJ (i + 1);
                    lpI (i + 1)
                  end
            in
              lpI 0
            end
        in
          case covType of
            FullCov =>
              let fun lpK j = if j >= k then () else (checkSymBlock (j * p * p); lpK (j + 1))
              in lpK 0 end
          | TiedCov => checkSymBlock 0
          | DiagCov => ()
          | SphericalCov => ()
        end
      val (precChol, logDetChol) = computePrecChol (covariances, covType, k, p)
    in
      {
        weights = normWeights,
        means = Tensor.contiguous means,
        covariances = Tensor.contiguous covariances,
        covType = covType,
        precChol = precChol,
        logDetChol = logDetChol,
        converged = true,
        nIter = 0,
        lowerBound = 0.0,
        nFeatures = p
      }
    end

  (* ---- Variational Bayesian Gaussian Mixture (Dirichlet Process Stick-Breaking) ---- *)

  fun fitBgmm (cfg : bgmm_config) (x : Tensor.f64) : bgmm_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val k = #nComponents cfg
      val () = checkClusterLimit ("Bgmm nComponents", k)
      val () = checkNonNegReal ("Bgmm regCovar", #regCovar cfg)
      val () = checkNonNegReal ("Bgmm tol", #tol cfg)
      val () = checkIterLimit ("Bgmm maxIter", #maxIter cfg)
      val () = checkPosInt ("Bgmm nInit", #nInit cfg)
      val () =
        if n < 1 then MlError.fail (MlError.EmptyData, "Bgmm requires >= 1 sample") else ()
      val alphaPrior =
        case #weightConcentrationPrior cfg of
          NONE => 1.0 / Real.fromInt k
        | SOME a => (checkPosReal ("Bgmm weightConcentrationPrior", a); a)
      val xCont = Tensor.contiguous x
      val xv = Tensor.toRealVector xCont
      val regEff = Real.max (#regCovar cfg, 1.0e~12)
      val fp = Real.fromInt p
      val fnN = Real.fromInt n

      (* Empirical data mean & covariance prior *)
      val meanPrior = RealArray.array (p, 0.0)
      val () =
        let
          fun lpR i =
            if i >= n then ()
            else
              let fun lpC c = if c >= p then () else (RealArray.update (meanPrior, c, RealArray.sub (meanPrior, c) + RealVector.sub (xv, i * p + c)); lpC (c + 1))
              in lpC 0; lpR (i + 1) end
          val () = lpR 0
          fun divC c = if c >= p then () else (RealArray.update (meanPrior, c, RealArray.sub (meanPrior, c) / fnN); divC (c + 1))
        in divC 0 end
      val covPriorArr = RealArray.array (p * p, 0.0)
      val () =
        let
          fun lpR i =
            if i >= n then ()
            else
              let
                val xOff = i * p
                fun lpC1 c1 =
                  if c1 >= p then ()
                  else
                    let
                      val d1 = RealVector.sub (xv, xOff + c1) - RealArray.sub (meanPrior, c1)
                      fun lpC2 c2 =
                        if c2 >= p then ()
                        else
                          let val d2 = RealVector.sub (xv, xOff + c2) - RealArray.sub (meanPrior, c2)
                          in RealArray.update (covPriorArr, c1 * p + c2, RealArray.sub (covPriorArr, c1 * p + c2) + d1 * d2); lpC2 (c2 + 1) end
                    in lpC2 0; lpC1 (c1 + 1) end
              in lpC1 0; lpR (i + 1) end
          val () = lpR 0
          fun divC1 c1 =
            if c1 >= p then ()
            else
              let fun divC2 c2 =
                    if c2 >= p then ()
                    else
                      let val reg = if c1 = c2 then regEff else 0.0
                      in RealArray.update (covPriorArr, c1 * p + c2, RealArray.sub (covPriorArr, c1 * p + c2) / fnN + reg); divC2 (c2 + 1) end
              in divC2 0; divC1 (c1 + 1) end
        in divC1 0 end
      val betaPrior = 1.0
      val nuPrior = fp

      fun runOne (seed : Word64.word) : bgmm_model =
        let
          val kInit = Int.min (k, n)
          val km = fitKMeans {
            nClusters = kInit, init = KMeansPlusPlus, algo = Elkan,
            nInit = 1, maxIter = 50, tol = 1.0e~4, seed = seed
          } xCont
          val lbls = Tensor.toList (#labels km)
          val initResp = RealArray.array (n * k, 0.0)
          val () =
            let
              fun fill (i, []) = ()
                | fill (i, l :: rest) =
                    (RealArray.update (initResp, i * k + Int64.toInt l, 1.0);
                     fill (i + 1, rest))
            in fill (0, lbls) end

          fun mStepVariational (resp : RealArray.array) =
            let
              val (_, empMeans, empCovs, nkVec) = gmmMStep (xv, n, p, k, #covType cfg, regEff, resp)
              val empMv = Tensor.toRealVector (Tensor.contiguous empMeans)
              val empCv = Tensor.toRealVector (Tensor.contiguous empCovs)

              (* Stick-breaking Dirichlet Process beta parameters (a_j, b_j) *)
              val aArr = RealArray.array (k, 0.0)
              val bArr = RealArray.array (k, 0.0)
              val () =
                let
                  fun tailSum (j, suffix) =
                    if j < 0 then ()
                    else
                      let val nj = RealVector.sub (nkVec, j)
                      in
                        RealArray.update (aArr, j, 1.0 + nj);
                        RealArray.update (bArr, j, alphaPrior + suffix);
                        tailSum (j - 1, suffix + nj)
                      end
                in
                  tailSum (k - 1, 0.0)
                end

              val wArr = RealArray.array (k, 0.0)
              val logPiArr = RealArray.array (k, 0.0)
              val () =
                let
                  fun lp (j, remStick, sumPsiB) =
                    if j >= k then ()
                    else
                      let
                        val aj = RealArray.sub (aArr, j)
                        val bj = RealArray.sub (bArr, j)
                        val eVk = aj / (aj + bj)
                        val wj = eVk * remStick
                        val logPij = Special.digamma aj - Special.digamma (aj + bj) + sumPsiB
                      in
                        RealArray.update (wArr, j, wj);
                        RealArray.update (logPiArr, j, logPij);
                        lp (j + 1, remStick * (1.0 - eVk), sumPsiB + Special.digamma bj - Special.digamma (aj + bj))
                      end
                in
                  lp (0, 1.0, 0.0)
                end
              val wSum = RealArray.foldl op+ 0.0 wArr
              val weights = Tensor.fromRealVector ([k], RealVector.tabulate (k, fn j => RealArray.sub (wArr, j) / wSum))

              val betaArr = RealVector.tabulate (k, fn j => betaPrior + RealVector.sub (nkVec, j))
              val nuArr = RealVector.tabulate (k, fn j => nuPrior + RealVector.sub (nkVec, j))
              val postMeansArr = RealArray.array (k * p, 0.0)
              val () =
                let
                  fun lpK j =
                    if j >= k then ()
                    else
                      let
                        val nj = RealVector.sub (nkVec, j)
                        val bj = RealVector.sub (betaArr, j)
                        val mOff = j * p
                        fun lpC c =
                          if c >= p then ()
                          else
                            (RealArray.update (postMeansArr, mOff + c,
                               (betaPrior * RealArray.sub (meanPrior, c) + nj * RealVector.sub (empMv, mOff + c)) / bj);
                             lpC (c + 1))
                      in lpC 0; lpK (j + 1) end
                in lpK 0 end
              val postMeans = Tensor.fromRealVector ([k, p], RealArray.vector postMeansArr)

              val postCovs =
                case #covType cfg of
                  FullCov =>
                    let
                      val cArr = RealArray.array (k * p * p, 0.0)
                      fun lpK j =
                        if j >= k then ()
                        else
                          let
                            val nj = RealVector.sub (nkVec, j)
                            val nuj = RealVector.sub (nuArr, j)
                            val bj = RealVector.sub (betaArr, j)
                            val cOff = j * p * p
                            val mOff = j * p
                            fun lpC1 c1 =
                              if c1 >= p then ()
                              else
                                let
                                  val dm1 = RealVector.sub (empMv, mOff + c1) - RealArray.sub (meanPrior, c1)
                                  fun lpC2 c2 =
                                    if c2 >= p then ()
                                    else
                                      let
                                        val dm2 = RealVector.sub (empMv, mOff + c2) - RealArray.sub (meanPrior, c2)
                                        val priorC = nuPrior * RealArray.sub (covPriorArr, c1 * p + c2)
                                        val empC = nj * RealVector.sub (empCv, cOff + c1 * p + c2)
                                        val cross = (betaPrior * nj / bj) * dm1 * dm2
                                        val reg = if c1 = c2 then regEff else 0.0
                                      in
                                        RealArray.update (cArr, cOff + c1 * p + c2,
                                          (priorC + empC + cross) / nuj + reg);
                                        lpC2 (c2 + 1)
                                      end
                                in lpC2 0; lpC1 (c1 + 1) end
                          in lpC1 0; lpK (j + 1) end
                      val () = lpK 0
                    in Tensor.fromRealVector ([k, p, p], RealArray.vector cArr) end
                | TiedCov =>
                    let
                      val cArr = RealArray.array (p * p, 0.0)
                      val nuTied = nuPrior + fnN
                      fun lpC1 c1 =
                        if c1 >= p then ()
                        else
                          let
                            fun lpC2 c2 =
                              if c2 >= p then ()
                              else
                                let
                                  fun sumComp (j, acc) =
                                    if j >= k then acc
                                    else
                                      let
                                        val nj = RealVector.sub (nkVec, j)
                                        val bj = RealVector.sub (betaArr, j)
                                        val mOff = j * p
                                        val dm1 = RealVector.sub (empMv, mOff + c1) - RealArray.sub (meanPrior, c1)
                                        val dm2 = RealVector.sub (empMv, mOff + c2) - RealArray.sub (meanPrior, c2)
                                      in
                                        sumComp (j + 1, acc + (betaPrior * nj / bj) * dm1 * dm2)
                                      end
                                  val priorC = nuPrior * RealArray.sub (covPriorArr, c1 * p + c2)
                                  val empC = fnN * RealVector.sub (empCv, c1 * p + c2)
                                  val reg = if c1 = c2 then regEff else 0.0
                                in
                                  RealArray.update (cArr, c1 * p + c2,
                                    (priorC + empC + sumComp (0, 0.0)) / nuTied + reg);
                                  lpC2 (c2 + 1)
                                end
                          in lpC2 0; lpC1 (c1 + 1) end
                      val () = lpC1 0
                    in Tensor.fromRealVector ([p, p], RealArray.vector cArr) end
                | DiagCov =>
                    let
                      val cArr = RealArray.array (k * p, 0.0)
                      fun lpK j =
                        if j >= k then ()
                        else
                          let
                            val nj = RealVector.sub (nkVec, j)
                            val nuj = RealVector.sub (nuArr, j)
                            val bj = RealVector.sub (betaArr, j)
                            val mOff = j * p
                            fun lpC c =
                              if c >= p then ()
                              else
                                let
                                  val dm = RealVector.sub (empMv, mOff + c) - RealArray.sub (meanPrior, c)
                                  val priorC = nuPrior * RealArray.sub (covPriorArr, c * p + c)
                                  val empC = nj * RealVector.sub (empCv, mOff + c)
                                  val cross = (betaPrior * nj / bj) * dm * dm
                                in
                                  RealArray.update (cArr, mOff + c, (priorC + empC + cross) / nuj + regEff);
                                  lpC (c + 1)
                                end
                          in lpC 0; lpK (j + 1) end
                      val () = lpK 0
                    in Tensor.fromRealVector ([k, p], RealArray.vector cArr) end
                | SphericalCov =>
                    let
                      val cArr = RealArray.array (k, 0.0)
                      val priorMeanDiag =
                        let fun tr (c, s) = if c >= p then s / fp else tr (c + 1, s + RealArray.sub (covPriorArr, c * p + c))
                        in tr (0, 0.0) end
                      fun lpK j =
                        if j >= k then ()
                        else
                          let
                            val nj = RealVector.sub (nkVec, j)
                            val nuj = RealVector.sub (nuArr, j)
                            val bj = RealVector.sub (betaArr, j)
                            val mOff = j * p
                            fun dmSq (c, s) =
                              if c >= p then s
                              else let val d = RealVector.sub (empMv, mOff + c) - RealArray.sub (meanPrior, c)
                                   in dmSq (c + 1, s + d * d) end
                            val priorC = nuPrior * priorMeanDiag
                            val empC = nj * RealVector.sub (empCv, j)
                            val cross = (betaPrior * nj / bj) * (dmSq (0, 0.0) / fp)
                          in
                            RealArray.update (cArr, j, (priorC + empC + cross) / nuj + regEff);
                            lpK (j + 1)
                          end
                      val () = lpK 0
                    in Tensor.fromRealVector ([k], RealArray.vector cArr) end

              val (pc, ld) = computePrecChol (postCovs, #covType cfg, k, p)
              val logLambdaTilde = RealVector.tabulate (k, fn j =>
                let
                  val nuj =
                    case #covType cfg of
                      TiedCov => nuPrior + fnN
                    | _ => RealVector.sub (nuArr, j)
                  fun sumDig (c, acc) =
                    if c >= p then acc
                    else sumDig (c + 1, acc + Special.digamma (0.5 * (nuj - Real.fromInt c)))
                in
                  sumDig (0, fp * Math.ln 2.0 + 2.0 * RealVector.sub (ld, j) - fp * Math.ln nuj)
                end)
              val stickConc = Tensor.fromRealVector ([k, 2],
                RealVector.tabulate (2 * k, fn idx =>
                  if idx mod 2 = 0 then RealArray.sub (aArr, idx div 2)
                  else RealArray.sub (bArr, idx div 2)))
            in
              (weights, postMeans, postCovs, stickConc, pc, ld, RealArray.vector logPiArr, logLambdaTilde, nuArr, betaArr)
            end

          fun vbEStep (means : Tensor.f64, pc : Tensor.f64, ld : RealVector.vector,
                       logPi : RealVector.vector, logLam : RealVector.vector,
                       nu : RealVector.vector, beta : RealVector.vector) =
            let
              (* Expected log p(X | Z, theta) under variational posterior:
                 0.5 * (E[ln|Lambda_k|] - p / beta_k - nu_k * (x - m_k)^T Sigma_k^-1 (x - m_k) / nu_k - p ln(2 pi))
                 where note precChol was computed on E[Sigma_k] = W_k^-1 / nu_k, so ||(x-m)*pc||^2 = nu_k * (x-m)^T W_k (x-m).
                 With E[(x-m)^T Lambda_k (x-m)] = p/beta_k + ||(x-m)*pc||^2 (since E[Lambda_k] = nu_k W_k = Sigma_k^-1):
                 log_gauss_prob already has -0.5 * (||...||^2 + p ln(2pi)) + ld; adjust by 0.5*(logLam - 2*ld - p/beta). *)
              val lg = estimateLogGaussianProb (xv, n, p, k, means, pc, ld, #covType cfg)
              val () =
                let
                  fun adjN i =
                    if i >= n then ()
                    else
                      let
                        val off = i * k
                        fun adjK j =
                          if j >= k then ()
                          else
                            let
                              val corr = 0.5 * (RealVector.sub (logLam, j) - 2.0 * RealVector.sub (ld, j) - fp / RealVector.sub (beta, j))
                            in
                              RealArray.update (lg, off + j, RealArray.sub (lg, off + j) + corr);
                              adjK (j + 1)
                            end
                      in adjK 0; adjN (i + 1) end
                in adjN 0 end
            in
              gmmEStepCore (lg, logPi, n, k)
            end

          val (w0, m0, c0, sc0, pc0, ld0, lp0, ll0, nu0, b0) = mStepVariational initResp

          fun vbLoop (iter : int, w, m, c, sc, pc, ld, lp, ll, nu, b, prevLb : real) : bgmm_model =
            let
              val (_, logResp, curLb) = vbEStep (m, pc, ld, lp, ll, nu, b)
              val change =
                if Real.isFinite curLb andalso Real.isFinite prevLb then Real.abs (curLb - prevLb)
                else Real.posInf
              val iter1 = iter + 1
            in
              if (iter > 0 andalso change <= #tol cfg) orelse iter1 >= #maxIter cfg then
                {
                  weights = w, means = m, covariances = c, covType = #covType cfg,
                  weightConcentration = sc, precChol = pc, logDetChol = ld,
                  logPiTilde = lp, logLambdaTilde = ll, nu = nu, beta = b,
                  converged = iter > 0 andalso change <= #tol cfg,
                  nIter = iter1, lowerBound = curLb, nFeatures = p
                }
              else
                let
                  val respArr = RealArray.tabulate (n * k, fn idx => Math.exp (RealArray.sub (logResp, idx)))
                  val (w1, m1, c1, sc1, pc1, ld1, lp1, ll1, nu1, b1) = mStepVariational respArr
                in
                  vbLoop (iter1, w1, m1, c1, sc1, pc1, ld1, lp1, ll1, nu1, b1, curLb)
                end
            end
        in
          vbLoop (0, w0, m0, c0, sc0, pc0, ld0, lp0, ll0, nu0, b0, Real.negInf)
        end

      fun multiInit (t : int, g : Random.gen, bestOpt : bgmm_model option) : bgmm_model =
        if t >= #nInit cfg then
          case bestOpt of SOME m => m | NONE => MlError.fail (MlError.InvalidConfig, "Bgmm nInit must be >= 1")
        else
          let
            val (s, g') = Random.word64 g
            val m = runOne s
            val bestNext = case bestOpt of NONE => SOME m | SOME b => if #lowerBound m > #lowerBound b then SOME m else SOME b
          in
            multiInit (t + 1, g', bestNext)
          end
    in
      multiInit (0, Random.fromSeed (#seed cfg), NONE)
    end

  fun predictProbaBgmm (m : bgmm_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkFeatureMatch (#nFeatures m, p, "predictProbaBgmm")
      val k = Tensor.dim (#weights m, 0)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val fp = Real.fromInt p
      val lg = estimateLogGaussianProb (xv, n, p, k, #means m, #precChol m, #logDetChol m, #covType m)
      val () =
        let
          fun adjN i =
            if i >= n then ()
            else
              let
                val off = i * k
                fun adjK j =
                  if j >= k then ()
                  else
                    let
                      val corr = 0.5 * (RealVector.sub (#logLambdaTilde m, j)
                                        - 2.0 * RealVector.sub (#logDetChol m, j)
                                        - fp / RealVector.sub (#beta m, j))
                    in
                      RealArray.update (lg, off + j, RealArray.sub (lg, off + j) + corr);
                      adjK (j + 1)
                    end
              in adjK 0; adjN (i + 1) end
        in adjN 0 end
      val (_, logResp, _) = gmmEStepCore (lg, #logPiTilde m, n, k)
    in
      Tensor.fromRealVector ([n, k], RealVector.tabulate (n * k, fn idx => Math.exp (RealArray.sub (logResp, idx))))
    end

  fun predictBgmm (m : bgmm_model) (x : Tensor.f64) : Tensor.i64 =
    Tensor.argmax {axis = SOME 1, keepdims = false} (predictProbaBgmm m x)

  fun bgmmParams (m : bgmm_model) =
    {
      weights = #weights m,
      means = #means m,
      covariances = #covariances m,
      covType = #covType m,
      weightConcentration = #weightConcentration m,
      converged = #converged m,
      nIter = #nIter m,
      lowerBound = #lowerBound m
    }

  (* ---- 6. Spectral Clustering ---- *)

  fun fitSpectral (cfg : spectral_config) (x : Tensor.f64) : spectral_result =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
      val k = #nClusters cfg
      val () = checkClusterLimit ("Spectral nClusters", k)
      val () = checkPosInt ("Spectral nInit", #nInit cfg)
      val () =
        if n < k then
          MlError.fail (MlError.InvalidInput, "nSamples must be >= nClusters")
        else ()
      val xCont = Tensor.contiguous x
      val wTriplets =
        case #affinity cfg of
          RbfAffinity gamma =>
            let
              val () = checkPosReal ("Spectral RBF gamma", gamma)
              val () = checkQuadraticLimit ("Spectral RBF", n, 16)
              val d2 = Tensor.pdist Tensor.DistSqEuclidean xCont
              val d2v = Tensor.toRealVector (Tensor.contiguous d2)
              fun buildI (i, acc) =
                if i >= n then acc
                else
                  let
                    fun buildJ (j, a) =
                      if j >= i then a
                      else
                        let val w = Math.exp (~gamma * RealVector.sub (d2v, i * n + j))
                        in
                          if w > 1.0e~15 then buildJ (j + 1, (i, j, w) :: (j, i, w) :: a)
                          else buildJ (j + 1, a)
                        end
                  in
                    buildI (i + 1, buildJ (0, acc))
                  end
            in
              buildI (0, [])
            end
        | NearestNeighborsAffinity nn =>
            let
              val () = checkPosInt ("Spectral nearestNeighbors", nn)
              val kEff = Int.min (n, nn)
              val idx = MlNeighbors.fitIndex {algo = MlNeighbors.AutoAlgo, metric = MlNeighbors.MetricEuclidean, leafSize = 30}
                          (MlMatrix.Dense xCont)
              val g = MlNeighbors.kneighborsGraph idx {x = MlMatrix.Dense xCont, nNeighbors = kEff, mode = "connectivity"}
              val rp = SparseMat.rowPtr g
              val ci = SparseMat.colIdx g
              val vs = SparseMat.valuesReal g
              fun symmRow (i, acc) =
                if i >= n then acc
                else
                  let
                    val s = Vector.sub (rp, i)
                    val e = Vector.sub (rp, i + 1)
                    fun lp (p, a) =
                      if p >= e then a
                      else
                        let val j = Vector.sub (ci, p)
                        in
                          if i = j then lp (p + 1, a)
                          else
                            let val v = 0.5 * RealVector.sub (vs, p)
                            in lp (p + 1, (i, j, v) :: (j, i, v) :: a) end
                        end
                  in
                    symmRow (i + 1, lp (s, acc))
                  end
            in
              symmRow (0, [])
            end
      val wMat = SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = wTriplets}
      (* Build symmetric normalized Laplacian L_sym = I - D^{-1/2} W D^{-1/2} with exact symmetry *)
      val deg = RealArray.array (n, 0.0)
      val () =
        let
          val rp = SparseMat.rowPtr wMat
          val vs = SparseMat.valuesReal wMat
          fun rowSum i =
            if i >= n then ()
            else
              let
                val s = Vector.sub (rp, i)
                val e = Vector.sub (rp, i + 1)
                fun lp (p, acc) = if p >= e then acc else lp (p + 1, acc + RealVector.sub (vs, p))
              in
                RealArray.update (deg, i, lp (s, 0.0));
                rowSum (i + 1)
              end
        in rowSum 0 end
      val invSqrtD = RealVector.tabulate (n, fn i =>
        let val d = RealArray.sub (deg, i)
        in if d <= 1.0e~12 then 0.0 else 1.0 / Math.sqrt d end)
      val lapTriplets =
        let
          val rp = SparseMat.rowPtr wMat
          val ci = SparseMat.colIdx wMat
          val vs = SparseMat.valuesReal wMat
          fun rowLp (i, acc) =
            if i >= n then acc
            else
              let
                val s = Vector.sub (rp, i)
                val e = Vector.sub (rp, i + 1)
                val di = RealVector.sub (invSqrtD, i)
                val diagAcc = (i, i, 1.0) :: acc
                fun colLp (p, a) =
                  if p >= e then a
                  else
                    let val j = Vector.sub (ci, p)
                    in
                      if j <= i then colLp (p + 1, a)
                      else
                        let val v = ~ (RealVector.sub (vs, p) * di * RealVector.sub (invSqrtD, j))
                        in colLp (p + 1, (i, j, v) :: (j, i, v) :: a) end
                    end
              in
                rowLp (i + 1, colLp (s, diagAcc))
              end
        in
          rowLp (0, [])
        end
      val lapMat = SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = lapTriplets}
      val eig = SparseEigen.eigsh {
        k = k, which = SparseEigen.SmallestAlg, tol = 1.0e~8,
        maxIter = Int.max (500, 20 * n), ncv = NONE,
        mode = SparseEigen.ModeRegular, seed = #seed cfg
      } {a = lapMat, b = NONE}
        handle SparseError.SparseError {message, ...} =>
          MlError.fail (MlError.ConvergenceFailure, "fitSpectral eigsh failed: " ^ message)
      val eigVecsRv = Tensor.toRealVector (Tensor.contiguous (#vectors eig))
      val embArr = RealArray.array (n * k, 0.0)
      val () =
        let
          fun fillR i =
            if i >= n then ()
            else
              let
                val off = i * k
                fun sumSq (c, acc) =
                  if c >= k then Math.sqrt acc
                  else
                    let val v = RealVector.sub (eigVecsRv, i * k + c)
                    in RealArray.update (embArr, off + c, v); sumSq (c + 1, acc + v * v) end
                val nrm = sumSq (0, 0.0)
                val () =
                  if nrm > 1.0e~12 then
                    let fun normC c = if c >= k then () else (RealArray.update (embArr, off + c, RealArray.sub (embArr, off + c) / nrm); normC (c + 1))
                    in normC 0 end
                  else ()
              in
                fillR (i + 1)
              end
        in fillR 0 end
      val embTensor = Tensor.fromRealVector ([n, k], RealArray.vector embArr)
      val km = fitKMeans {
        nClusters = k, init = KMeansPlusPlus, algo = Elkan,
        nInit = #nInit cfg, maxIter = 300, tol = 1.0e~4, seed = #seed cfg
      } embTensor
    in
      {
        labels = #labels km,
        affinityMatrix = wMat
      }
    end

  fun spectralLabels (r : spectral_result) : Tensor.i64 = #labels r
  fun spectralAffinityMatrix (r : spectral_result) : SparseMat.f64 = #affinityMatrix r

  (* ---- 7. MeanShift, AffinityPropagation, BIRCH ---- *)

  fun estimateBandwidth ({quantile, nSamples, seed} : {quantile : real, nSamples : int option, seed : Word64.word})
                        (x : Tensor.f64) : real =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        (checkFiniteReal ("estimateBandwidth quantile", quantile);
         if quantile <= 0.0 orelse quantile > 1.0 then
           MlError.fail (MlError.InvalidConfig, "estimateBandwidth quantile must be in (0, 1]")
         else ())
      val xSub =
        case nSamples of
          NONE => Tensor.contiguous x
        | SOME m =>
            let val () = checkPosInt ("estimateBandwidth nSamples", m)
            in
              if m >= n then Tensor.contiguous x
              else
                let val (idxT, _) = Tensor.randChoice {n = n, k = m, replace = false, weights = NONE} (Random.fromSeed seed)
                in MlMatrix.takeRows (x, idxT) end
            end
      val ns = Tensor.dim (xSub, 0)
      val () = checkQuadraticLimit ("estimateBandwidth", ns, 8)
      val k = Int.max (1, Real.floor (Real.fromInt ns * quantile))
      val dMat = Tensor.pdist Tensor.DistEuclidean xSub
      val sortedD = Tensor.sort {axis = 1, descending = false} dMat
      val sv = Tensor.toRealVector (Tensor.contiguous sortedD)
      val colIdx = Int.min (ns - 1, k - 1)
      fun sumCol (i, acc) =
        if i >= ns then acc / Real.fromInt ns
        else sumCol (i + 1, acc + RealVector.sub (sv, i * ns + colIdx))
      val bw = sumCol (0, 0.0)
    in
      if bw <= 0.0 then 1.0 else bw
    end

  fun fitMeanShift (cfg : meanshift_config) (x : Tensor.f64) : meanshift_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkPosInt ("MeanShift minBinFreq", #minBinFreq cfg)
      val () = checkIterLimit ("MeanShift maxIter", #maxIter cfg)
      val bw =
        case #bandwidth cfg of
          SOME b => (checkPosReal ("MeanShift bandwidth", b); b)
        | NONE => estimateBandwidth {quantile = 0.3, nSamples = SOME (Int.min (n, 500)), seed = 0w42} x
      val xCont = Tensor.contiguous x
      val xv = Tensor.toRealVector xCont
      val stopTol = 1.0e~3 * bw

      (* Initial seeds *)
      val seedsList =
        if not (#binSeeding cfg) then
          List.tabulate (n, fn i => RealVector.tabulate (p, fn c => RealVector.sub (xv, i * p + c)))
        else
          let
            fun cmpKey (a : RealVector.vector, b : RealVector.vector) : order =
              let
                fun lp c =
                  if c >= p then EQUAL
                  else
                    let
                      val va = RealVector.sub (a, c)
                      val vb = RealVector.sub (b, c)
                    in
                      if va < vb then LESS
                      else if va > vb then GREATER
                      else lp (c + 1)
                    end
              in
                lp 0
              end
            fun sortKeys xs =
              let
                fun merge ([], ys) = ys
                  | merge (xs, []) = xs
                  | merge (x :: xs, y :: ys) =
                      if cmpKey (x, y) <> GREATER then x :: merge (xs, y :: ys)
                      else y :: merge (x :: xs, ys)
                fun ms [] = []
                  | ms [x] = [x]
                  | ms l =
                      let val h = List.length l div 2
                      in merge (ms (List.take (l, h)), ms (List.drop (l, h))) end
              in
                ms xs
              end
            val keys = List.tabulate (n, fn i =>
              RealVector.tabulate (p, fn c =>
                let
                  val v = RealVector.sub (xv, i * p + c)
                  val q = v / bw
                in
                  if Real.isFinite q then
                    let val snapped = Real.realRound q * bw
                    in if Real.isFinite snapped then snapped else v end
                  else v
                end))
            val sortedKeys = sortKeys keys
            fun groupRuns ([], acc) = acc
              | groupRuns (k0 :: rest, acc) =
                  let
                    fun takeSame ([], cnt) = ([], cnt)
                      | takeSame (k1 :: rs, cnt) =
                          if cmpKey (k0, k1) = EQUAL then takeSame (rs, cnt + 1)
                          else (k1 :: rs, cnt)
                    val (rem, cnt) = takeSame (rest, 1)
                  in
                    groupRuns (rem, (k0, cnt) :: acc)
                  end
            val buckets = groupRuns (sortedKeys, [])
            val filt = List.filter (fn (_, cnt) => cnt >= #minBinFreq cfg) buckets
            val useList = if List.null filt then buckets else filt
          in
            List.map #1 useList
          end

      fun shiftSeed (s0 : RealVector.vector) : RealVector.vector * int * int =
        let
          val cur = RealArray.array (p, 0.0)
          val nxt = RealArray.array (p, 0.0)
          val () = RealArray.copyVec {src = s0, dst = cur, di = 0}
          fun iterLp it =
            if it >= #maxIter cfg then (RealArray.vector cur, 0, it)
            else
              let
                fun clr c = if c >= p then () else (RealArray.update (nxt, c, 0.0); clr (c + 1))
                val () = clr 0
                fun accum (i, cnt) =
                  if i >= n then cnt
                  else if l2DistRowArr (xv, i * p, cur, 0, p) <= bw then
                    let
                      val xOff = i * p
                      fun addC c = if c >= p then () else (RealArray.update (nxt, c, RealArray.sub (nxt, c) + RealVector.sub (xv, xOff + c)); addC (c + 1))
                    in addC 0; accum (i + 1, cnt + 1) end
                  else accum (i + 1, cnt)
                val cnt = accum (0, 0)
              in
                if cnt = 0 then (RealArray.vector cur, 0, it + 1)
                else
                  let
                    val fc = Real.fromInt cnt
                    fun divC c = if c >= p then () else (RealArray.update (nxt, c, RealArray.sub (nxt, c) / fc); divC (c + 1))
                    val () = divC 0
                    val stepDist = l2DistRowArr (RealArray.vector cur, 0, nxt, 0, p)
                    val () = RealArray.copy {src = nxt, dst = cur, di = 0}
                  in
                    if stepDist <= stopTol then (RealArray.vector cur, cnt, it + 1)
                    else iterLp (it + 1)
                  end
              end
        in
          iterLp 0
        end

      val shifted = List.map shiftSeed seedsList
      val maxIt = List.foldl (fn ((_, _, it), mx) => Int.max (mx, it)) 0 shifted
      (* Recount points within bw of each converged mode and sort descending by density *)
      val scored = List.map (fn (cVec, _, _) =>
        let
          fun cntPts (i, acc) =
            if i >= n then acc
            else if l2DistRow (xv, i * p, cVec, 0, p) <= bw then cntPts (i + 1, acc + 1)
            else cntPts (i + 1, acc)
        in
          (cVec, cntPts (0, 0))
        end) shifted
      val nonEmpty = List.filter (fn (_, cnt) => cnt > 0) scored
      val candModes = if List.null nonEmpty then scored else nonEmpty
      fun sortDesc xs =
        let
          fun merge ([], ys) = ys
            | merge (xs, []) = xs
            | merge ((x as (_, c1)) :: xs, (y as (_, c2)) :: ys) =
                if c1 >= c2 then x :: merge (xs, y :: ys) else y :: merge (x :: xs, ys)
          fun ms [] = []
            | ms [x] = [x]
            | ms l = let val h = List.length l div 2 in merge (ms (List.take (l, h)), ms (List.drop (l, h))) end
        in ms xs end
      val sortedModes = sortDesc candModes

      (* Merge modes within bandwidth *)
      val uniqueModesRev = ref ([] : RealVector.vector list)
      val () =
        List.app (fn (mVec, _) =>
          let
            val nearExisting =
              List.exists (fn ex => l2DistRow (mVec, 0, ex, 0, p) <= bw) (!uniqueModesRev)
          in
            if not nearExisting then uniqueModesRev := mVec :: !uniqueModesRev else ()
          end) sortedModes
      val modes = List.rev (!uniqueModesRev)
      val kModes = List.length modes
      val centersTensor =
        let
          val arr = RealArray.array (kModes * p, 0.0)
          fun fill (j, []) = ()
            | fill (j, mv :: rest) =
                (RealArray.copyVec {src = mv, dst = arr, di = j * p}; fill (j + 1, rest))
        in
          fill (0, modes);
          Tensor.fromRealVector ([kModes, p], RealArray.vector arr)
        end
      val model0 = {
        clusterCenters = centersTensor,
        labels = Tensor.zeros TensorDtype.i64 [n],
        nIter = maxIt,
        bandwidth = bw,
        clusterAll = #clusterAll cfg,
        nFeatures = p
      }
      val labels =
        let
          val dMat = Tensor.cdist Tensor.DistEuclidean (xCont, centersTensor)
          val dv = Tensor.toRealVector (Tensor.contiguous dMat)
          val arr = Array.array (n, ~1)
          fun lp i =
            if i >= n then ()
            else
              let
                val rowOff = i * kModes
                fun bestJ (j, bJ, bD) =
                  if j >= kModes then (bJ, bD)
                  else
                    let val d = RealVector.sub (dv, rowOff + j)
                    in if d < bD then bestJ (j + 1, j, d) else bestJ (j + 1, bJ, bD) end
                val (bJ, bD) = bestJ (1, 0, RealVector.sub (dv, rowOff))
              in
                if #clusterAll cfg orelse bD <= bw then Array.update (arr, i, bJ) else ();
                lp (i + 1)
              end
          val () = lp 0
        in
          i64VecFromIntArray (arr, n)
        end
    in
      {
        clusterCenters = #clusterCenters model0,
        labels = labels,
        nIter = maxIt,
        bandwidth = bw,
        clusterAll = #clusterAll cfg,
        nFeatures = p
      }
    end

  fun predictMeanShift (m : meanshift_model) (x : Tensor.f64) : Tensor.i64 =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkFeatureMatch (#nFeatures m, p, "predictMeanShift")
      val kModes = Tensor.dim (#clusterCenters m, 0)
      val dMat = Tensor.cdist Tensor.DistEuclidean (Tensor.contiguous x, #clusterCenters m)
      val dv = Tensor.toRealVector (Tensor.contiguous dMat)
      val arr = Array.array (n, ~1)
      fun lp i =
        if i >= n then ()
        else
          let
            val rowOff = i * kModes
            fun bestJ (j, bJ, bD) =
              if j >= kModes then (bJ, bD)
              else
                let val d = RealVector.sub (dv, rowOff + j)
                in if d < bD then bestJ (j + 1, j, d) else bestJ (j + 1, bJ, bD) end
            val (bJ, bD) = bestJ (1, 0, RealVector.sub (dv, rowOff))
          in
            if #clusterAll m orelse bD <= #bandwidth m then Array.update (arr, i, bJ) else ();
            lp (i + 1)
          end
      val () = lp 0
    in
      i64VecFromIntArray (arr, n)
    end

  fun meanShiftInfo (m : meanshift_model) =
    {clusterCenters = #clusterCenters m, labels = #labels m, nIter = #nIter m}

  (* ---- Affinity Propagation ---- *)

  fun medianOfList (xs : real list) : real =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) = if x <= y then x :: merge (xs, y :: ys) else y :: merge (x :: xs, ys)
      fun ms [] = []
        | ms [x] = [x]
        | ms l = let val h = List.length l div 2 in merge (ms (List.take (l, h)), ms (List.drop (l, h))) end
      val s = ms xs
      val len = List.length s
    in
      if len = 0 then 0.0
      else if len mod 2 = 1 then List.nth (s, len div 2)
      else 0.5 * (List.nth (s, len div 2 - 1) + List.nth (s, len div 2))
    end

  fun fitAffinityProp (cfg : affinity_prop_config) (x : Tensor.f64) : affinity_prop_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val damp = #damping cfg
      val () =
        (checkFiniteReal ("AffinityPropagation damping", damp);
         if damp < 0.5 orelse damp >= 1.0 then
           MlError.fail (MlError.InvalidConfig, "AffinityPropagation damping must be in [0.5, 1.0)")
         else ())
      val () = checkIterLimit ("AffinityPropagation maxIter", #maxIter cfg)
      val () = checkPosInt ("AffinityPropagation convergenceIter", #convergenceIter cfg)
      val () = Option.app (fn pr => checkFiniteReal ("AffinityPropagation preference", pr)) (#preference cfg)
      val xCont = Tensor.contiguous x
    in
      if n = 1 then
        {
          clusterCentersIndices = Tensor.zeros TensorDtype.i64 [1],
          clusterCenters = xCont,
          labels = Tensor.zeros TensorDtype.i64 [1],
          nIter = 0,
          nFeatures = p
        }
      else
        let
          val () = checkQuadraticLimit ("AffinityPropagation", n, 32)
          val convIterEff = Int.min (#convergenceIter cfg, #maxIter cfg)
          val () =
            if IntInf.> (IntInf.* (IntInf.fromInt convIterEff, IntInf.fromInt n), #maxBytes MlError.defaultLimits) then
              MlError.fail (MlError.LimitExceeded, "AffinityPropagation convergence history exceeds maxBytes")
            else ()
          val d2Mat = Tensor.pdist Tensor.DistSqEuclidean xCont
          val d2v = Tensor.toRealVector (Tensor.contiguous d2Mat)
          val sArr = RealArray.array (n * n, 0.0)
          val offDiags = ref ([] : real list)
          val () =
            let
              fun lp i =
                if i >= n then ()
                else
                  let
                    fun lpJ j =
                      if j >= n then ()
                      else
                        let val s = ~ (RealVector.sub (d2v, i * n + j))
                        in
                          RealArray.update (sArr, i * n + j, s);
                          if i <> j then offDiags := s :: !offDiags else ();
                          lpJ (j + 1)
                        end
                  in lpJ 0; lp (i + 1) end
            in lp 0 end
          val pref =
            case #preference cfg of
              SOME pr => pr
            | NONE => medianOfList (!offDiags)
          val () =
            let
              fun setDiag i = if i >= n then () else (RealArray.update (sArr, i * n + i, pref); setDiag (i + 1))
            in setDiag 0 end

          (* Small deterministic symmetry-breaking noise to avoid 2-cycles *)
          val () =
            let
              val epsNoise = 1.0e~12 * Real.max (1.0, Real.abs pref)
              fun addJit (i, g) =
                if i >= n * n then ()
                else
                  let val (u, g') = Random.real g
                  in
                    RealArray.update (sArr, i, RealArray.sub (sArr, i) + epsNoise * (u - 0.5));
                    addJit (i + 1, g')
                  end
            in
              addJit (0, Random.fromSeed 0w1)
            end

          val aArr = RealArray.array (n * n, 0.0)
          val rArr = RealArray.array (n * n, 0.0)
          val exHist = Array.array (convIterEff * n, false)
          val oneMinusDamp = 1.0 - damp

          fun stepAP (iter : int) : int =
            if iter >= #maxIter cfg then iter
            else
              let
                (* Update Responsibilities R(i, k) *)
                fun updR i =
                  if i >= n then ()
                  else
                    let
                      val rowOff = i * n
                      (* Find max and second-max of A(i, k') + S(i, k') *)
                      fun findTop2 (k, b1K, b1V, b2V) =
                        if k >= n then (b1K, b1V, b2V)
                        else
                          let val v = RealArray.sub (aArr, rowOff + k) + RealArray.sub (sArr, rowOff + k)
                          in
                            if v > b1V then findTop2 (k + 1, k, v, b1V)
                            else if v > b2V then findTop2 (k + 1, b1K, b1V, v)
                            else findTop2 (k + 1, b1K, b1V, b2V)
                          end
                      val (b1K, b1V, b2V) = findTop2 (0, 0, Real.negInf, Real.negInf)
                      fun writeR k =
                        if k >= n then ()
                        else
                          let
                            val mxOther = if k = b1K then b2V else b1V
                            val rawR = RealArray.sub (sArr, rowOff + k) - mxOther
                            val rNew = if Real.isFinite rawR then rawR else 0.0
                            val idx = rowOff + k
                          in
                            RealArray.update (rArr, idx, damp * RealArray.sub (rArr, idx) + oneMinusDamp * rNew);
                            writeR (k + 1)
                          end
                    in
                      writeR 0;
                      updR (i + 1)
                    end
                val () = updR 0

                (* Update Availabilities A(i, k) *)
                fun updA k =
                  if k >= n then ()
                  else
                    let
                      fun sumPos (i, acc) =
                        if i >= n then acc
                        else if i = k then sumPos (i + 1, acc)
                        else
                          let val r = RealArray.sub (rArr, i * n + k)
                          in sumPos (i + 1, acc + (if r > 0.0 then r else 0.0)) end
                      val sp = sumPos (0, 0.0)
                      val rkk = RealArray.sub (rArr, k * n + k)
                      fun writeA i =
                        if i >= n then ()
                        else
                          let
                            val idx = i * n + k
                            val aNew =
                              if i = k then sp
                              else
                                let
                                  val rik = RealArray.sub (rArr, idx)
                                  val sumExcl = sp - (if rik > 0.0 then rik else 0.0)
                                in
                                  Real.min (0.0, rkk + sumExcl)
                                end
                          in
                            RealArray.update (aArr, idx, damp * RealArray.sub (aArr, idx) + oneMinusDamp * aNew);
                            writeA (i + 1)
                          end
                    in
                      writeA 0;
                      updA (k + 1)
                    end
                val () = updA 0

                val convSlot = iter mod convIterEff
                val curExCount = ref 0
                val () =
                  let
                    fun mark k =
                      if k >= n then ()
                      else
                        let val isEx = RealArray.sub (rArr, k * n + k) + RealArray.sub (aArr, k * n + k) > 0.0
                        in
                          if isEx then curExCount := !curExCount + 1 else ();
                          Array.update (exHist, convSlot * n + k, isEx);
                          mark (k + 1)
                        end
                  in mark 0 end
                val converged =
                  if iter + 1 < #convergenceIter cfg orelse !curExCount = 0 then false
                  else
                    let
                      fun allSame k =
                        if k >= n then true
                        else
                          let
                            val refVal = Array.sub (exHist, k)
                            fun chkSlot s =
                              if s >= convIterEff then true
                              else Array.sub (exHist, s * n + k) = refVal andalso chkSlot (s + 1)
                          in
                            chkSlot 1 andalso allSame (k + 1)
                          end
                    in
                      allSame 0
                    end
                val iter1 = iter + 1
              in
                if converged then iter1 else stepAP iter1
              end

          val nIter = stepAP 0
          val exListRev =
            let
              fun collect (k, acc) =
                if k >= n then acc
                else if RealArray.sub (rArr, k * n + k) + RealArray.sub (aArr, k * n + k) > 0.0 then
                  collect (k + 1, k :: acc)
                else collect (k + 1, acc)
            in
              collect (0, [])
            end
          val exList =
            if List.null exListRev then [0]
            else List.rev exListRev
          val kEx = List.length exList
          val exVec = Vector.fromList exList
          val exIdxTensor = Tensor.fromList TensorDtype.i64 ([kEx], List.map Int64.fromInt exList)
          val exCenters = MlMatrix.takeRows (xCont, exIdxTensor)
          val labels = Array.array (n, 0)
          val () =
            let
              fun assign i =
                if i >= n then ()
                else
                  let
                    fun bestC (c, bC, bSim) =
                      if c >= kEx then bC
                      else
                        let
                          val ex = Vector.sub (exVec, c)
                          val sim = if i = ex then 0.0 else RealArray.sub (sArr, i * n + ex)
                        in
                          if sim > bSim then bestC (c + 1, c, sim) else bestC (c + 1, bC, bSim)
                        end
                  in
                    Array.update (labels, i, bestC (0, 0, Real.negInf));
                    assign (i + 1)
                  end
              fun pinExemplars c =
                if c >= kEx then ()
                else (Array.update (labels, Vector.sub (exVec, c), c); pinExemplars (c + 1))
            in
              assign 0;
              pinExemplars 0
            end
        in
          {
            clusterCentersIndices = exIdxTensor,
            clusterCenters = exCenters,
            labels = i64VecFromIntArray (labels, n),
            nIter = nIter,
            nFeatures = p
          }
        end
    end

  fun predictAffinityProp (m : affinity_prop_model) (x : Tensor.f64) : Tensor.i64 =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkFeatureMatch (#nFeatures m, p, "predictAffinityProp")
      val k = Tensor.dim (#clusterCenters m, 0)
      val d2 = Tensor.cdist Tensor.DistSqEuclidean (Tensor.contiguous x, #clusterCenters m)
      val d2v = Tensor.toRealVector (Tensor.contiguous d2)
      val arr = Array.array (n, 0)
      fun lp i =
        if i >= n then ()
        else
          let
            val rowOff = i * k
            fun bestJ (j, bJ, bD) =
              if j >= k then bJ
              else
                let val d = RealVector.sub (d2v, rowOff + j)
                in if d < bD then bestJ (j + 1, j, d) else bestJ (j + 1, bJ, bD) end
          in
            Array.update (arr, i, bestJ (1, 0, RealVector.sub (d2v, rowOff)));
            lp (i + 1)
          end
      val () = lp 0
    in
      i64VecFromIntArray (arr, n)
    end

  fun affinityPropInfo (m : affinity_prop_model) =
    {
      clusterCentersIndices = #clusterCentersIndices m,
      clusterCenters = #clusterCenters m,
      labels = #labels m,
      nIter = #nIter m
    }

  (* ---- BIRCH (CF-Tree) ---- *)

  datatype cf_node =
      CfLeaf of {subs : cf_entry list ref}
    | CfInternal of {subs : cf_entry list ref}
  and cf_entry = CfEntry of {
    n : int ref,
    ls : RealArray.array,
    m2 : real ref,
    centroid : RealArray.array,
    child : cf_node option
  }

  fun fitBirch (cfg : birch_config) (x : Tensor.f64) : birch_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val thresh = #threshold cfg
      val bf = #branchingFactor cfg
      val () = checkPosReal ("Birch threshold", thresh)
      val () = if bf < 2 then MlError.fail (MlError.InvalidConfig, "Birch branchingFactor must be >= 2") else ()
      val () = Option.app (fn k => checkClusterLimit ("Birch nClusters", k)) (#nClusters cfg)
      val xCont = Tensor.contiguous x
      val xv = Tensor.toRealVector xCont
      val threshSq = thresh * thresh

      fun mkEntryFromSample (xOff : int) : cf_entry =
        let
          val ls = RealArray.tabulate (p, fn c => RealVector.sub (xv, xOff + c))
          val cent = RealArray.tabulate (p, fn c => RealVector.sub (xv, xOff + c))
        in
          CfEntry {n = ref 1, ls = ls, m2 = ref 0.0, centroid = cent, child = NONE}
        end

      fun entryCentroid (CfEntry e) = #centroid e

      (* Welford exact incremental radius squared: avoids catastrophic cancellation of SS/n - ||LS/n||^2. *)
      fun mergeRadiusSq (CfEntry e, xOff : int) : real * real =
        let
          val nOld = !(#n e)
          val n1 = nOld + 1
          val fn1 = Real.fromInt n1
          val d2 = sqDistRowArr (xv, xOff, #centroid e, 0, p)
          val m2New = !(#m2 e) + (Real.fromInt nOld / fn1) * d2
          val rSq = Real.max (0.0, m2New / fn1)
        in
          (rSq, m2New)
        end

      fun absorbSample (CfEntry e, xOff : int) : unit =
        let
          val nOld = !(#n e)
          val nNew = nOld + 1
          val fnNew = Real.fromInt nNew
          val d2 = sqDistRowArr (xv, xOff, #centroid e, 0, p)
          val m2New = !(#m2 e) + (Real.fromInt nOld / fnNew) * d2
          fun upd c =
            if c >= p then ()
            else
              let
                val xVal = RealVector.sub (xv, xOff + c)
                val lNew = RealArray.sub (#ls e, c) + xVal
              in
                RealArray.update (#ls e, c, lNew);
                RealArray.update (#centroid e, c, lNew / fnNew);
                upd (c + 1)
              end
        in
          upd 0;
          #n e := nNew;
          #m2 e := m2New
        end

      fun mergeEntries (entries : cf_entry list, childOpt : cf_node option) : cf_entry =
        let
          val ls = RealArray.array (p, 0.0)
          val cent = RealArray.array (p, 0.0)
          val nTot = ref 0
          val () =
            List.app (fn CfEntry e =>
              (nTot := !nTot + !(#n e);
               let fun lp c = if c >= p then () else (RealArray.update (ls, c, RealArray.sub (ls, c) + RealArray.sub (#ls e, c)); lp (c + 1))
               in lp 0 end)) entries
          val fnTot = Real.fromInt (Int.max (1, !nTot))
          val () =
            let fun lp c = if c >= p then () else (RealArray.update (cent, c, RealArray.sub (ls, c) / fnTot); lp (c + 1))
            in lp 0 end
          val m2Tot = ref 0.0
          val () =
            List.app (fn CfEntry e =>
              let val d2 = sqDistArrArr (#centroid e, 0, cent, 0, p)
              in m2Tot := !m2Tot + !(#m2 e) + Real.fromInt (!(#n e)) * d2 end) entries
        in
          CfEntry {n = nTot, ls = ls, m2 = m2Tot, centroid = cent, child = childOpt}
        end

      fun closestEntryToSample (entries : cf_entry list, xOff : int) : cf_entry =
        case entries of
          [] => MlError.fail (MlError.InvalidInput, "Birch internal empty node")
        | e0 :: rest =>
            let
              val d0 = sqDistRowArr (xv, xOff, entryCentroid e0, 0, p)
              fun lp ([], best, _) = best
                | lp (e :: es, best, bD) =
                    let val d = sqDistRowArr (xv, xOff, entryCentroid e, 0, p)
                    in if d < bD then lp (es, e, d) else lp (es, best, bD) end
            in
              lp (rest, e0, d0)
            end

      fun splitEntries (entries : cf_entry list) : cf_entry list * cf_entry list =
        let
          val vec = Vector.fromList entries
          val m = Vector.length vec
          fun findFarthest (i, j, bI, bJ, bD) =
            if i >= m then (bI, bJ)
            else if j >= m then findFarthest (i + 1, i + 2, bI, bJ, bD)
            else
              let val d = sqDistArrArr (entryCentroid (Vector.sub (vec, i)), 0,
                                        entryCentroid (Vector.sub (vec, j)), 0, p)
              in
                if d > bD then findFarthest (i, j + 1, i, j, d)
                else findFarthest (i, j + 1, bI, bJ, bD)
              end
          val (s1, s2) = findFarthest (0, 1, 0, 1, ~1.0)
          val c1 = entryCentroid (Vector.sub (vec, s1))
          val c2 = entryCentroid (Vector.sub (vec, s2))
          fun part (idx, g1, g2) =
            if idx >= m then (List.rev g1, List.rev g2)
            else if idx = s1 then part (idx + 1, Vector.sub (vec, idx) :: g1, g2)
            else if idx = s2 then part (idx + 1, g1, Vector.sub (vec, idx) :: g2)
            else
              let
                val e = Vector.sub (vec, idx)
                val d1 = sqDistArrArr (entryCentroid e, 0, c1, 0, p)
                val d2 = sqDistArrArr (entryCentroid e, 0, c2, 0, p)
              in
                if d1 <= d2 then part (idx + 1, e :: g1, g2)
                else part (idx + 1, g1, e :: g2)
              end
        in
          part (0, [], [])
        end

      fun insertNode (node : cf_node, xOff : int) : cf_node option =
        case node of
          CfLeaf {subs} =>
            if List.null (!subs) then
              (subs := [mkEntryFromSample xOff]; NONE)
            else
              let
                val closest = closestEntryToSample (!subs, xOff)
                val (rSq, _) = mergeRadiusSq (closest, xOff)
              in
                if rSq <= threshSq then
                  (absorbSample (closest, xOff); NONE)
                else
                  let val newList = mkEntryFromSample xOff :: !subs
                  in
                    if List.length newList <= bf then (subs := newList; NONE)
                    else
                      let val (g1, g2) = splitEntries newList
                      in
                        subs := g1;
                        SOME (CfLeaf {subs = ref g2})
                      end
                  end
              end
        | CfInternal {subs} =>
            let
              val closest as CfEntry ce = closestEntryToSample (!subs, xOff)
              val childNode = valOf (#child ce)
              val splitOpt = insertNode (childNode, xOff)
              val () = absorbSample (closest, xOff)
            in
              case splitOpt of
                NONE => NONE
              | SOME newChild =>
                  let
                    val childList1 = case childNode of CfLeaf {subs = s} => !s | CfInternal {subs = s} => !s
                    val childList2 = case newChild of CfLeaf {subs = s} => !s | CfInternal {subs = s} => !s
                    val rep1 = mergeEntries (childList1, SOME childNode)
                    val rep2 = mergeEntries (childList2, SOME newChild)
                    val updated = rep2 :: List.map (fn e =>
                      case e of
                        CfEntry r => if #child r = SOME childNode then rep1 else e) (!subs)
                  in
                    if List.length updated <= bf then (subs := updated; NONE)
                    else
                      let val (g1, g2) = splitEntries updated
                      in
                        subs := g1;
                        SOME (CfInternal {subs = ref g2})
                      end
                  end
            end

      val rootRef = ref (CfLeaf {subs = ref []})
      val () =
        let
          fun lp i =
            if i >= n then ()
            else
              let
                val splitOpt = insertNode (!rootRef, i * p)
              in
                (case splitOpt of
                   NONE => ()
                 | SOME rightChild =>
                     let
                       val leftChild = !rootRef
                       val l1 = case leftChild of CfLeaf {subs = s} => !s | CfInternal {subs = s} => !s
                       val l2 = case rightChild of CfLeaf {subs = s} => !s | CfInternal {subs = s} => !s
                       val e1 = mergeEntries (l1, SOME leftChild)
                       val e2 = mergeEntries (l2, SOME rightChild)
                     in
                       rootRef := CfInternal {subs = ref [e1, e2]}
                     end);
                lp (i + 1)
              end
        in lp 0 end

      fun collectLeaves (node : cf_node, acc : cf_entry list) : cf_entry list =
        case node of
          CfLeaf {subs} => List.revAppend (!subs, acc)
        | CfInternal {subs} =>
            List.foldl (fn (CfEntry e, a) =>
              case #child e of NONE => a | SOME ch => collectLeaves (ch, a)) acc (!subs)

      val subEntries = collectLeaves (!rootRef, [])
      val nSub = List.length subEntries
      val subArr = RealArray.array (nSub * p, 0.0)
      val () =
        let
          fun fill (j, []) = ()
            | fill (j, e :: rest) =
                (RealArray.copy {src = entryCentroid e, dst = subArr, di = j * p};
                 fill (j + 1, rest))
        in fill (0, subEntries) end
      val subCenters = Tensor.fromRealVector ([nSub, p], RealArray.vector subArr)
      val subLabels =
        case #nClusters cfg of
          NONE => Tensor.arangeInt {start = 0, stop = nSub, step = 1}
        | SOME k =>
            if nSub <= k then Tensor.arangeInt {start = 0, stop = nSub, step = 1}
            else agglomerativeLabels (fitAgglomerative {
                   nClusters = SOME k, distanceThreshold = NONE,
                   linkage = WardLinkage, metric = Tensor.DistEuclidean
                 } subCenters)
      val subLblVec = Vector.fromList (List.map Int64.toInt (Tensor.toList subLabels))

      val labels =
        let
          val d2 = Tensor.cdist Tensor.DistSqEuclidean (xCont, subCenters)
          val d2v = Tensor.toRealVector (Tensor.contiguous d2)
          val arr = Array.array (n, 0)
          fun lp i =
            if i >= n then ()
            else
              let
                val rowOff = i * nSub
                fun bestJ (j, bJ, bD) =
                  if j >= nSub then bJ
                  else
                    let val d = RealVector.sub (d2v, rowOff + j)
                    in if d < bD then bestJ (j + 1, j, d) else bestJ (j + 1, bJ, bD) end
                val subIdx = bestJ (1, 0, RealVector.sub (d2v, rowOff))
              in
                Array.update (arr, i, Vector.sub (subLblVec, subIdx));
                lp (i + 1)
              end
          val () = lp 0
        in
          i64VecFromIntArray (arr, n)
        end
    in
      {
        subclusterCenters = subCenters,
        subclusterLabels = subLabels,
        labels = labels,
        nFeatures = p
      }
    end

  fun transformBirch (m : birch_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (_, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkFeatureMatch (#nFeatures m, p, "transformBirch")
    in
      Tensor.cdist Tensor.DistEuclidean (Tensor.contiguous x, #subclusterCenters m)
    end

  fun predictBirch (m : birch_model) (x : Tensor.f64) : Tensor.i64 =
    let
      val dMat = transformBirch m x
      val n = Tensor.dim (dMat, 0)
      val nSub = Tensor.dim (dMat, 1)
      val dv = Tensor.toRealVector (Tensor.contiguous dMat)
      val subLblVec = Vector.fromList (List.map Int64.toInt (Tensor.toList (#subclusterLabels m)))
      val arr = Array.array (n, 0)
      fun lp i =
        if i >= n then ()
        else
          let
            val rowOff = i * nSub
            fun bestJ (j, bJ, bD) =
              if j >= nSub then bJ
              else
                let val d = RealVector.sub (dv, rowOff + j)
                in if d < bD then bestJ (j + 1, j, d) else bestJ (j + 1, bJ, bD) end
            val subIdx = bestJ (1, 0, RealVector.sub (dv, rowOff))
          in
            Array.update (arr, i, Vector.sub (subLblVec, subIdx));
            lp (i + 1)
          end
      val () = lp 0
    in
      i64VecFromIntArray (arr, n)
    end

  fun birchInfo (m : birch_model) =
    {
      subclusterCenters = #subclusterCenters m,
      subclusterLabels = #subclusterLabels m,
      labels = #labels m
    }

  (* ---- 8. First-Class `MlPipe` Clusterer Adapters ---- *)

  fun asKMeans (cfg : kmeans_config) : MlPipe.clusterer_spec = {
    name = "KMeans",
    fit = fn x =>
      let val m = fitKMeans cfg x
      in {name = "KMeans", labels = #labels m, predict = SOME (predictKMeans m)} end
  }

  fun asMiniBatchKMeans (cfg : minibatch_config) : MlPipe.clusterer_spec = {
    name = "MiniBatchKMeans",
    fit = fn x =>
      let val m = fitMiniBatchKMeans cfg x
      in {name = "MiniBatchKMeans", labels = #labels m, predict = SOME (predictKMeans m)} end
  }

  fun asKMedoids (cfg : kmedoids_config) : MlPipe.clusterer_spec = {
    name = "KMedoids",
    fit = fn x =>
      let val m = fitKMedoids cfg x
      in {name = "KMedoids", labels = #labels m, predict = SOME (predictKMedoids m)} end
  }

  fun asDbscan (cfg : dbscan_config) : MlPipe.clusterer_spec = {
    name = "Dbscan",
    fit = fn x =>
      let val r = fitDbscan cfg x
      in {name = "Dbscan", labels = dbscanLabels r, predict = NONE} end
  }

  fun asOptics (cfg : optics_config) : MlPipe.clusterer_spec = {
    name = "Optics",
    fit = fn x =>
      let val r = fitOptics cfg x
      in {name = "Optics", labels = opticsLabels r, predict = NONE} end
  }

  fun asHdbscan (cfg : hdbscan_config) : MlPipe.clusterer_spec = {
    name = "Hdbscan",
    fit = fn x =>
      let val m = fitHdbscan cfg x
      in {name = "Hdbscan", labels = hdbscanLabels m, predict = NONE} end
  }

  fun asAgglomerative (cfg : agglomerative_config) : MlPipe.clusterer_spec = {
    name = "AgglomerativeClustering",
    fit = fn x =>
      let val m = fitAgglomerative cfg x
      in {name = "AgglomerativeClustering", labels = agglomerativeLabels m, predict = NONE} end
  }

  fun asGmm (cfg : gmm_config) : MlPipe.clusterer_spec = {
    name = "GaussianMixture",
    fit = fn x =>
      let val m = fitGmm cfg x
      in {name = "GaussianMixture", labels = predictGmm m x, predict = SOME (predictGmm m)} end
  }

  fun asBgmm (cfg : bgmm_config) : MlPipe.clusterer_spec = {
    name = "BayesianGaussianMixture",
    fit = fn x =>
      let val m = fitBgmm cfg x
      in {name = "BayesianGaussianMixture", labels = predictBgmm m x, predict = SOME (predictBgmm m)} end
  }

  fun asSpectral (cfg : spectral_config) : MlPipe.clusterer_spec = {
    name = "SpectralClustering",
    fit = fn x =>
      let val r = fitSpectral cfg x
      in {name = "SpectralClustering", labels = spectralLabels r, predict = NONE} end
  }

  fun asMeanShift (cfg : meanshift_config) : MlPipe.clusterer_spec = {
    name = "MeanShift",
    fit = fn x =>
      let val m = fitMeanShift cfg x
      in {name = "MeanShift", labels = #labels m, predict = SOME (predictMeanShift m)} end
  }

  fun asAffinityProp (cfg : affinity_prop_config) : MlPipe.clusterer_spec = {
    name = "AffinityPropagation",
    fit = fn x =>
      let val m = fitAffinityProp cfg x
      in {name = "AffinityPropagation", labels = #labels m, predict = SOME (predictAffinityProp m)} end
  }

  fun asBirch (cfg : birch_config) : MlPipe.clusterer_spec = {
    name = "Birch",
    fit = fn x =>
      let val m = fitBirch cfg x
      in {name = "Birch", labels = #labels m, predict = SOME (predictBirch m)} end
  }
end
