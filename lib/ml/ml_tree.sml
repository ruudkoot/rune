(* Classification and regression decision trees (CART) with cost-complexity
   pruning, Random Forests, Extra-Trees, and AdaBoost ensembles.

   Implements: ML_TREE *)
structure MlTree :> ML_TREE =
struct
  datatype class_criterion = Gini | Entropy | LogLossCrit
  datatype reg_criterion = SquaredError | FriedmanMse | AbsoluteError | PoissonCrit
  datatype max_features =
      AllFeatures
    | SqrtFeatures
    | Log2Features
    | FractionFeatures of real
    | CountFeatures of int

  type cart_tree = {
    feature : int vector,
    threshold : RealVector.vector,
    leftChild : int vector,
    rightChild : int vector,
    impurity : RealVector.vector,
    nNodeSamples : int vector,
    weightedSamples : RealVector.vector,
    value : Tensor.f64
  }

  type tree_config = {
    maxDepth : int option,
    minSamplesSplit : int,
    minSamplesLeaf : int,
    minWeightFractionLeaf : real,
    maxFeatures : max_features,
    minImpurityDecrease : real,
    ccpAlpha : real,
    seed : Word64.word
  }

  type forest_config = {
    nEstimators : int,
    tree : tree_config,
    bootstrap : bool,
    oobScore : bool,
    maxSamples : real option
  }

  type adaboost_config = {
    nEstimators : int,
    learningRate : real,
    maxDepth : int,
    seed : Word64.word
  }

  type dt_classifier = {
    classes : Tensor.i64,
    nFeatures : int,
    tree : cart_tree
  }

  type dt_regressor = {
    nFeatures : int,
    tree : cart_tree
  }

  type rf_classifier = {
    classes : Tensor.i64,
    nFeatures : int,
    trees : cart_tree vector,
    oobScore : real option
  }

  type rf_regressor = {
    nFeatures : int,
    trees : cart_tree vector,
    oobScore : real option
  }

  type et_classifier = {
    classes : Tensor.i64,
    nFeatures : int,
    trees : cart_tree vector
  }

  type et_regressor = {
    nFeatures : int,
    trees : cart_tree vector
  }

  type adaboost_classifier = {
    classes : Tensor.i64,
    nFeatures : int,
    trees : cart_tree vector,
    estimatorWeights : RealVector.vector
  }

  type adaboost_regressor = {
    nFeatures : int,
    trees : cart_tree vector,
    estimatorWeights : RealVector.vector
  }

  val defaultTreeConfig : tree_config = {
    maxDepth = NONE,
    minSamplesSplit = 2,
    minSamplesLeaf = 1,
    minWeightFractionLeaf = 0.0,
    maxFeatures = AllFeatures,
    minImpurityDecrease = 0.0,
    ccpAlpha = 0.0,
    seed = 0w42
  }

  val defaultForestConfig : forest_config = {
    nEstimators = 100,
    tree = defaultTreeConfig,
    bootstrap = true,
    oobScore = false,
    maxSamples = NONE
  }

  val defaultAdaBoostConfig : adaboost_config = {
    nEstimators = 50,
    learningRate = 1.0,
    maxDepth = 1,
    seed = 0w42
  }

  val leafSentinel : int = ~1
  val undefFeature : int = ~2
  val ln2 : real = Math.ln 2.0

  (* Self-contained O(n log n) stable mergesort for int arrays. *)
  fun sortIntArray (cmp : int * int -> order) (arr : int array) : unit =
    let
      val n = Array.length arr
    in
      if n <= 1 then ()
      else
        let
          val tmp = Array.array (n, 0)
          fun insSort (lo, hi) =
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
                          case cmp (key, v) of
                            LESS => (Array.update (arr, j, v); shift (j - 1))
                          | _ => Array.update (arr, j, key)
                        end
                  in
                    shift i;
                    lp (i + 1)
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
                if i > mid andalso j > hi then ()
                else if i > mid then
                  (Array.update (arr, k, Array.sub (tmp, j)); lp (i, j + 1, k + 1))
                else if j > hi then
                  (Array.update (arr, k, Array.sub (tmp, i)); lp (i + 1, j, k + 1))
                else
                  let
                    val vi = Array.sub (tmp, i)
                    val vj = Array.sub (tmp, j)
                  in
                    case cmp (vj, vi) of
                      LESS => (Array.update (arr, k, vj); lp (i, j + 1, k + 1))
                    | _ => (Array.update (arr, k, vi); lp (i + 1, j, k + 1))
                  end
            in
              lp (lo, mid + 1, lo)
            end
          fun sortRange (lo, hi) =
            if hi - lo <= 15 then insSort (lo, hi)
            else
              let
                val mid = lo + (hi - lo) div 2
              in
                sortRange (lo, mid);
                sortRange (mid + 1, hi);
                merge (lo, mid, hi)
              end
        in
          sortRange (0, n - 1)
        end
    end

  (* ---- Config & Input Validation Helpers ---- *)

  fun validateTreeConfig (cfg : tree_config) : int =
    let
      val lim = MlError.defaultLimits
      val effMaxDepth =
        case #maxDepth cfg of
          NONE => #maxTreeDepth lim
        | SOME d =>
            if d < 0 then
              MlError.fail (MlError.InvalidConfig, "maxDepth must be >= 0")
            else if d > #maxTreeDepth lim then
              MlError.fail (MlError.LimitExceeded, "maxDepth exceeds maxTreeDepth")
            else
              d
      val () =
        if #minSamplesSplit cfg < 2 then
          MlError.fail (MlError.InvalidConfig, "minSamplesSplit must be >= 2")
        else if #minSamplesLeaf cfg < 1 then
          MlError.fail (MlError.InvalidConfig, "minSamplesLeaf must be >= 1")
        else if not (Real.isFinite (#minWeightFractionLeaf cfg))
                orelse #minWeightFractionLeaf cfg < 0.0
                orelse #minWeightFractionLeaf cfg > 0.5 then
          MlError.fail (MlError.InvalidConfig,
            "minWeightFractionLeaf must be finite in [0.0, 0.5]")
        else if not (Real.isFinite (#minImpurityDecrease cfg))
                orelse #minImpurityDecrease cfg < 0.0 then
          MlError.fail (MlError.InvalidConfig,
            "minImpurityDecrease must be finite and >= 0.0")
        else if not (Real.isFinite (#ccpAlpha cfg))
                orelse #ccpAlpha cfg < 0.0 then
          MlError.fail (MlError.InvalidConfig, "ccpAlpha must be finite and >= 0.0")
        else
          (case #maxFeatures cfg of
             AllFeatures => ()
           | SqrtFeatures => ()
           | Log2Features => ()
           | FractionFeatures f =>
               if not (Real.isFinite f) orelse f <= 0.0 orelse f > 1.0 then
                 MlError.fail (MlError.InvalidConfig,
                   "FractionFeatures must be finite in (0.0, 1.0]")
               else ()
           | CountFeatures k =>
               if k < 1 then
                 MlError.fail (MlError.InvalidConfig, "CountFeatures must be >= 1")
               else ())
    in
      effMaxDepth
    end

  fun validateForestConfig (cfg : forest_config) : int =
    let
      val lim = MlError.defaultLimits
      val _ = validateTreeConfig (#tree cfg)
      val () =
        if #nEstimators cfg < 1 then
          MlError.fail (MlError.InvalidConfig, "nEstimators must be >= 1")
        else if #nEstimators cfg > #maxTrees lim then
          MlError.fail (MlError.LimitExceeded, "nEstimators exceeds maxTrees")
        else if #oobScore cfg andalso not (#bootstrap cfg) then
          MlError.fail (MlError.InvalidConfig, "oobScore requires bootstrap = true")
        else
          (case #maxSamples cfg of
             NONE => ()
           | SOME s =>
               if not (Real.isFinite s) orelse s <= 0.0 orelse s > 1.0 then
                 MlError.fail (MlError.InvalidConfig,
                   "maxSamples must be finite in (0.0, 1.0]")
               else ())
    in
      #nEstimators cfg
    end

  fun validateAdaConfig (nEstimators : int, learningRate : real, maxDepth : int) : unit =
    let
      val lim = MlError.defaultLimits
    in
      if nEstimators < 1 then
        MlError.fail (MlError.InvalidConfig, "nEstimators must be >= 1")
      else if nEstimators > #maxTrees lim then
        MlError.fail (MlError.LimitExceeded, "nEstimators exceeds maxTrees")
      else if not (Real.isFinite learningRate) orelse learningRate <= 0.0 then
        MlError.fail (MlError.InvalidConfig, "learningRate must be finite and > 0.0")
      else if maxDepth < 1 then
        MlError.fail (MlError.InvalidConfig, "maxDepth must be >= 1")
      else if maxDepth > #maxTreeDepth lim then
        MlError.fail (MlError.LimitExceeded, "maxDepth exceeds maxTreeDepth")
      else
        ()
    end

  fun resolveMaxFeatures (mf : max_features, p : int) : int =
    case mf of
      AllFeatures => p
    | SqrtFeatures => Int.max (1, Real.floor (Math.sqrt (Real.fromInt p)))
    | Log2Features => Int.max (1, Real.floor (Math.ln (Real.fromInt p) / ln2))
    | FractionFeatures f => Int.max (1, Int.min (p, Real.floor (f * Real.fromInt p)))
    | CountFeatures k => Int.min (p, k)

  fun bsearchI64 (v : Int64.int vector, x : Int64.int) : int =
    let
      fun go (lo, hi) =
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

  (* ---- Cart Tree Validation & Reconstruction ---- *)

  fun validateClassesTensor (classes : Tensor.i64) : int =
    let
      val lim = MlError.defaultLimits
      val k =
        case Tensor.shape classes of
          [m] =>
            if m <= 0 then
              MlError.fail (MlError.EmptyData, "classes tensor is empty")
            else if m > #maxClasses lim then
              MlError.fail (MlError.LimitExceeded, "classes exceeds maxClasses")
            else
              m
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "classes must be 1-D, got rank " ^ Int.toString (List.length s))
      val cv = Tensor.toVector classes
      fun checkAsc i =
        if i >= k then ()
        else if Int64.< (Vector.sub (cv, i - 1), Vector.sub (cv, i)) then checkAsc (i + 1)
        else MlError.fail (MlError.InvalidInput, "classes must be strictly ascending and unique")
      val () = checkAsc 1
    in
      k
    end

  fun validateCartTree (nFeatures : int, expectedOut : int option, t : cart_tree) : int =
    let
      val lim = MlError.defaultLimits
      val () =
        if nFeatures < 1 then
          MlError.fail (MlError.InvalidInput, "nFeatures must be >= 1")
        else if nFeatures > #maxFeatures lim then
          MlError.fail (MlError.LimitExceeded, "nFeatures exceeds maxFeatures")
        else ()
      val nNodes = Vector.length (#feature t)
      val () =
        if nNodes < 1 then
          MlError.fail (MlError.InvalidInput, "cart_tree must have at least 1 node")
        else if nNodes > #maxNodes lim then
          MlError.fail (MlError.LimitExceeded, "cart_tree node count exceeds maxNodes")
        else if Vector.length (#leftChild t) <> nNodes
                orelse Vector.length (#rightChild t) <> nNodes
                orelse RealVector.length (#threshold t) <> nNodes
                orelse RealVector.length (#impurity t) <> nNodes
                orelse Vector.length (#nNodeSamples t) <> nNodes
                orelse RealVector.length (#weightedSamples t) <> nNodes then
          MlError.fail (MlError.ShapeMismatch, "cart_tree vector lengths do not match")
        else ()
      val (valRows, valCols) =
        case Tensor.shape (#value t) of
          [r, c] => (r, c)
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "cart_tree value must be 2-D, got rank " ^ Int.toString (List.length s))
      val () =
        if valRows <> nNodes orelse valCols < 1 then
          MlError.fail (MlError.ShapeMismatch, "cart_tree value shape mismatch")
        else
          (case expectedOut of
             SOME eo =>
               if valCols <> eo then
                 MlError.fail (MlError.ShapeMismatch,
                   "cart_tree value output dim " ^ Int.toString valCols ^
                   " does not match expected " ^ Int.toString eo)
               else ()
           | NONE => ())
      val valRv = Tensor.toRealVector (Tensor.contiguous (#value t))
      val valLen = RealVector.length valRv
      val () =
        let
          fun chkVal i =
            if i >= valLen then ()
            else if Real.isFinite (RealVector.sub (valRv, i)) then chkVal (i + 1)
            else MlError.fail (MlError.NonFiniteInput, "cart_tree value contains non-finite entry")
        in
          chkVal 0
        end
      val featV = #feature t
      val thrV = #threshold t
      val leftV = #leftChild t
      val rightV = #rightChild t
      val impV = #impurity t
      val nsV = #nNodeSamples t
      val wsV = #weightedSamples t
      val () =
        let
          fun chkNode u =
            if u >= nNodes then ()
            else
              let
                val lc = Vector.sub (leftV, u)
                val rc = Vector.sub (rightV, u)
                val f = Vector.sub (featV, u)
                val thr = RealVector.sub (thrV, u)
                val imp = RealVector.sub (impV, u)
                val ns = Vector.sub (nsV, u)
                val ws = RealVector.sub (wsV, u)
              in
                if not (Real.isFinite thr) orelse not (Real.isFinite imp) orelse not (Real.isFinite ws) then
                  MlError.fail (MlError.NonFiniteInput, "cart_tree node contains non-finite scalar")
                else if imp < ~1.0e~12 orelse ns < 0 orelse ws < 0.0 then
                  MlError.fail (MlError.InvalidInput, "cart_tree node contains negative impurity or count")
                else if lc = leafSentinel then
                  if rc <> leafSentinel then
                    MlError.fail (MlError.InvalidInput, "leaf node must have rightChild = ~1")
                  else chkNode (u + 1)
                else
                  if lc < 0 orelse lc >= nNodes orelse rc < 0 orelse rc >= nNodes then
                    MlError.fail (MlError.InvalidInput, "cart_tree child index out of bounds")
                  else if f < 0 orelse f >= nFeatures then
                    MlError.fail (MlError.InvalidInput, "cart_tree feature index out of bounds")
                  else
                    chkNode (u + 1)
              end
        in
          chkNode 0
        end
      (* Acyclicity, tree-ness (no shared DAG nodes), and depth check via DFS *)
      val color = Array.array (nNodes, 0)
      fun dfs (u : int, depth : int) : unit =
        if depth > #maxTreeDepth lim then
          MlError.fail (MlError.LimitExceeded, "cart_tree depth exceeds maxTreeDepth")
        else
          let
            val c = Array.sub (color, u)
          in
            if c <> 0 then
              MlError.fail (MlError.InvalidInput, "cart_tree contains cycle or shared node")
            else
              let
                val lc = Vector.sub (leftV, u)
                val rc = Vector.sub (rightV, u)
              in
                Array.update (color, u, 1);
                if lc <> leafSentinel then
                  (dfs (lc, depth + 1); dfs (rc, depth + 1))
                else ();
                Array.update (color, u, 2)
              end
          end
      val () = dfs (0, 0)
    in
      valCols
    end

  (* ---- Mutable Tree Builder ---- *)

  type tree_buf = {
    nOutputs : int,
    count : int ref,
    cap : int ref,
    feat : int array ref,
    thr : RealArray.array ref,
    left : int array ref,
    right : int array ref,
    imp : RealArray.array ref,
    nSamp : int array ref,
    wSamp : RealArray.array ref,
    vals : RealArray.array ref
  }

  fun newTreeBuf (nOutputs : int) : tree_buf =
    let
      val initCap = 32
    in
      {
        nOutputs = nOutputs,
        count = ref 0,
        cap = ref initCap,
        feat = ref (Array.array (initCap, undefFeature)),
        thr = ref (RealArray.array (initCap, 0.0)),
        left = ref (Array.array (initCap, leafSentinel)),
        right = ref (Array.array (initCap, leafSentinel)),
        imp = ref (RealArray.array (initCap, 0.0)),
        nSamp = ref (Array.array (initCap, 0)),
        wSamp = ref (RealArray.array (initCap, 0.0)),
        vals = ref (RealArray.array (initCap * nOutputs, 0.0))
      }
    end

  fun ensureCap (buf : tree_buf) : unit =
    let
      val n = !(#count buf)
      val c = !(#cap buf)
    in
      if n < c then ()
      else
        let
          val newCap = c * 2
          val no = #nOutputs buf
          fun growInt (r : int array ref, def : int) =
            let
              val old = !r
              val arr = Array.tabulate (newCap, fn i => if i < n then Array.sub (old, i) else def)
            in r := arr end
          fun growReal (r : RealArray.array ref, mul : int) =
            let
              val old = !r
              val limN = n * mul
              val arr = RealArray.tabulate (newCap * mul, fn i =>
                if i < limN then RealArray.sub (old, i) else 0.0)
            in r := arr end
        in
          growInt (#feat buf, undefFeature);
          growReal (#thr buf, 1);
          growInt (#left buf, leafSentinel);
          growInt (#right buf, leafSentinel);
          growReal (#imp buf, 1);
          growInt (#nSamp buf, 0);
          growReal (#wSamp buf, 1);
          growReal (#vals buf, no);
          #cap buf := newCap
        end
    end

  fun allocNode (buf : tree_buf, impurityVal : real, nSamplesVal : int,
                 weightedVal : real, nodeVals : RealArray.array) : int =
    let
      val () = ensureCap buf
      val u = !(#count buf)
      val no = #nOutputs buf
      val () =
        if u + 1 > #maxNodes MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "tree node count exceeds maxNodes")
        else ()
      val () = #count buf := u + 1
      val () = Array.update (!(#feat buf), u, undefFeature)
      val () = RealArray.update (!(#thr buf), u, 0.0)
      val () = Array.update (!(#left buf), u, leafSentinel)
      val () = Array.update (!(#right buf), u, leafSentinel)
      val () = RealArray.update (!(#imp buf), u, Real.max (0.0, impurityVal))
      val () = Array.update (!(#nSamp buf), u, nSamplesVal)
      val () = RealArray.update (!(#wSamp buf), u, weightedVal)
      val dstVals = !(#vals buf)
      val base = u * no
      fun copyV k =
        if k >= no then ()
        else (RealArray.update (dstVals, base + k, RealArray.sub (nodeVals, k)); copyV (k + 1))
      val () = copyV 0
    in
      u
    end

  fun setSplit (buf : tree_buf, u : int, f : int, thresholdVal : real, l : int, r : int) : unit =
    (Array.update (!(#feat buf), u, f);
     RealArray.update (!(#thr buf), u, thresholdVal);
     Array.update (!(#left buf), u, l);
     Array.update (!(#right buf), u, r))

  fun freezeTreeBuf (buf : tree_buf) : cart_tree =
    let
      val n = !(#count buf)
      val no = #nOutputs buf
      val fArr = !(#feat buf)
      val tArr = !(#thr buf)
      val lArr = !(#left buf)
      val rArr = !(#right buf)
      val iArr = !(#imp buf)
      val nsArr = !(#nSamp buf)
      val wsArr = !(#wSamp buf)
      val vArr = !(#vals buf)
    in
      {
        feature = Vector.tabulate (n, fn i => Array.sub (fArr, i)),
        threshold = RealVector.tabulate (n, fn i => RealArray.sub (tArr, i)),
        leftChild = Vector.tabulate (n, fn i => Array.sub (lArr, i)),
        rightChild = Vector.tabulate (n, fn i => Array.sub (rArr, i)),
        impurity = RealVector.tabulate (n, fn i => RealArray.sub (iArr, i)),
        nNodeSamples = Vector.tabulate (n, fn i => Array.sub (nsArr, i)),
        weightedSamples = RealVector.tabulate (n, fn i => RealArray.sub (wsArr, i)),
        value = Tensor.fromRealVector ([n, no], RealVector.tabulate (n * no, fn i => RealArray.sub (vArr, i)))
      }
    end

  (* ---- Breiman Minimal Cost-Complexity Pruning & Path ---- *)

  fun compactCartTree (t : cart_tree, nOutputs : int, isLeaf : bool array) : cart_tree =
    let
      val nOld = Vector.length (#feature t)
      val featV = #feature t
      val thrV = #threshold t
      val leftV = #leftChild t
      val rightV = #rightChild t
      val impV = #impurity t
      val nsV = #nNodeSamples t
      val wsV = #weightedSamples t
      val valRv = Tensor.toRealVector (Tensor.contiguous (#value t))
      val oldToNew = Array.array (nOld, ~1)
      val orderRev = ref ([] : int list)
      val nextId = ref 0
      fun visit u =
        let
          val newId = !nextId
        in
          nextId := newId + 1;
          Array.update (oldToNew, u, newId);
          orderRev := u :: !orderRev;
          if Array.sub (isLeaf, u) orelse Vector.sub (leftV, u) = leafSentinel then ()
          else
            (visit (Vector.sub (leftV, u));
             visit (Vector.sub (rightV, u)))
        end
      val () = visit 0
      val order = Vector.fromList (List.rev (!orderRev))
      val nNew = Vector.length order
      val newFeat = Vector.tabulate (nNew, fn i =>
        let val u = Vector.sub (order, i)
        in if Array.sub (isLeaf, u) then undefFeature else Vector.sub (featV, u) end)
      val newThr = RealVector.tabulate (nNew, fn i =>
        let val u = Vector.sub (order, i)
        in if Array.sub (isLeaf, u) then 0.0 else RealVector.sub (thrV, u) end)
      val newLeft = Vector.tabulate (nNew, fn i =>
        let val u = Vector.sub (order, i)
        in
          if Array.sub (isLeaf, u) orelse Vector.sub (leftV, u) = leafSentinel then leafSentinel
          else Array.sub (oldToNew, Vector.sub (leftV, u))
        end)
      val newRight = Vector.tabulate (nNew, fn i =>
        let val u = Vector.sub (order, i)
        in
          if Array.sub (isLeaf, u) orelse Vector.sub (rightV, u) = leafSentinel then leafSentinel
          else Array.sub (oldToNew, Vector.sub (rightV, u))
        end)
      val newImp = RealVector.tabulate (nNew, fn i => RealVector.sub (impV, Vector.sub (order, i)))
      val newNs = Vector.tabulate (nNew, fn i => Vector.sub (nsV, Vector.sub (order, i)))
      val newWs = RealVector.tabulate (nNew, fn i => RealVector.sub (wsV, Vector.sub (order, i)))
      val newVal = RealVector.tabulate (nNew * nOutputs, fn idx =>
        let
          val i = idx div nOutputs
          val k = idx mod nOutputs
          val u = Vector.sub (order, i)
        in
          RealVector.sub (valRv, u * nOutputs + k)
        end)
    in
      {
        feature = newFeat,
        threshold = newThr,
        leftChild = newLeft,
        rightChild = newRight,
        impurity = newImp,
        nNodeSamples = newNs,
        weightedSamples = newWs,
        value = Tensor.fromRealVector ([nNew, nOutputs], newVal)
      }
    end

  fun computeCcpPathAndPrune (t : cart_tree, nOutputs : int, ccpAlphaOpt : real option)
      : {ccpAlphas : Tensor.f64, impurities : Tensor.f64, pruned : cart_tree} =
    let
      val nNodes = Vector.length (#feature t)
      val leftV = #leftChild t
      val rightV = #rightChild t
      val impV = #impurity t
      val wsV = #weightedSamples t
      val rootW = Real.max (1.0e~300, RealVector.sub (wsV, 0))
      val risk = RealVector.tabulate (nNodes, fn u =>
        (RealVector.sub (wsV, u) / rootW) * RealVector.sub (impV, u))
      val isLeaf = Array.tabulate (nNodes, fn u => Vector.sub (leftV, u) = leafSentinel)
      val isDead = Array.array (nNodes, false)
      val nLeaves = Array.array (nNodes, 1)
      val subRisk = Array.array (nNodes, 0.0)

      fun computeStats () : unit =
        let
          fun lp u =
            if u < 0 then ()
            else if Array.sub (isDead, u) then lp (u - 1)
            else if Array.sub (isLeaf, u) then
              (Array.update (nLeaves, u, 1);
               Array.update (subRisk, u, RealVector.sub (risk, u));
               lp (u - 1))
            else
              let
                val l = Vector.sub (leftV, u)
                val r = Vector.sub (rightV, u)
              in
                Array.update (nLeaves, u, Array.sub (nLeaves, l) + Array.sub (nLeaves, r));
                Array.update (subRisk, u, Array.sub (subRisk, l) + Array.sub (subRisk, r));
                lp (u - 1)
              end
        in
          lp (nNodes - 1)
        end

      fun markDead u =
        if Array.sub (isDead, u) then ()
        else
          (Array.update (isDead, u, true);
           if Vector.sub (leftV, u) <> leafSentinel then
             (markDead (Vector.sub (leftV, u));
              markDead (Vector.sub (rightV, u)))
           else ())

      val () = computeStats ()
      val alphasRev = ref [0.0]
      val impsRev = ref [Array.sub (subRisk, 0)]
      val prunedSnapshot : bool array option ref = ref NONE
      val () =
        case ccpAlphaOpt of
          SOME a => if a <= 0.0 then prunedSnapshot := SOME (Array.tabulate (nNodes, fn i => Array.sub (isLeaf, i))) else ()
        | NONE => ()

      fun step (prevAlpha : real) : unit =
        if Array.sub (isLeaf, 0) then ()
        else
          let
            fun findMin (u, bestA) =
              if u >= nNodes then bestA
              else if Array.sub (isDead, u) orelse Array.sub (isLeaf, u) then findMin (u + 1, bestA)
              else
                let
                  val nl = Array.sub (nLeaves, u)
                  val a =
                    if nl <= 1 then 0.0
                    else Real.max (0.0, (RealVector.sub (risk, u) - Array.sub (subRisk, u)) / Real.fromInt (nl - 1))
                in
                  if a < bestA then findMin (u + 1, a) else findMin (u + 1, bestA)
                end
            val minA = findMin (0, 1.0 / 0.0)
            val effA = Real.max (prevAlpha, minA)
            val () =
              case (ccpAlphaOpt, !prunedSnapshot) of
                (SOME targetA, NONE) =>
                  if effA > targetA then
                    prunedSnapshot := SOME (Array.tabulate (nNodes, fn i => Array.sub (isLeaf, i)))
                  else ()
              | _ => ()
            val tol =
              if minA > 0.0 then minA * (1.0 + 1.0e~12)
              else 1.0e~15 * RealVector.sub (risk, 0)
            fun collapseTopDown u =
              if Array.sub (isDead, u) orelse Array.sub (isLeaf, u) then ()
              else
                let
                  val nl = Array.sub (nLeaves, u)
                  val a =
                    if nl <= 1 then 0.0
                    else Real.max (0.0, (RealVector.sub (risk, u) - Array.sub (subRisk, u)) / Real.fromInt (nl - 1))
                in
                  if a <= tol then
                    (Array.update (isLeaf, u, true);
                     if Vector.sub (leftV, u) <> leafSentinel then
                       (markDead (Vector.sub (leftV, u));
                        markDead (Vector.sub (rightV, u)))
                     else ())
                  else if Vector.sub (leftV, u) <> leafSentinel then
                    (collapseTopDown (Vector.sub (leftV, u));
                     collapseTopDown (Vector.sub (rightV, u)))
                  else ()
                end
            val () = collapseTopDown 0
            val () = computeStats ()
          in
            alphasRev := effA :: !alphasRev;
            impsRev := Array.sub (subRisk, 0) :: !impsRev;
            step effA
          end

      val () = step 0.0
      val finalLeaves =
        case !prunedSnapshot of
          SOME arr => arr
        | NONE => isLeaf
      val prunedTree =
        case ccpAlphaOpt of
          NONE => t
        | SOME a =>
            if a <= 0.0 then t
            else compactCartTree (t, nOutputs, finalLeaves)
      val alphasList = List.rev (!alphasRev)
      val impsList = List.rev (!impsRev)
    in
      {
        ccpAlphas = Tensor.fromList TensorDtype.f64 ([List.length alphasList], alphasList),
        impurities = Tensor.fromList TensorDtype.f64 ([List.length impsList], impsList),
        pruned = prunedTree
      }
    end

  (* ---- Shared Feature Column Extraction & Sampling Helpers ---- *)

  fun safeMidpoint (a : real, b : real) : real =
    let val m = 0.5 * a + 0.5 * b
    in if not (Real.isFinite m) orelse m >= b orelse m < a then a else m end

  fun safeInterp (lo : real, hi : real, u : real) : real =
    let val raw = lo * (1.0 - u) + hi * u
    in if not (Real.isFinite raw) orelse raw >= hi orelse raw < lo then lo else raw end

  fun extractColumns (xv : RealVector.vector, n : int, p : int) : RealVector.vector vector =
    Vector.tabulate (p, fn f =>
      RealVector.tabulate (n, fn i => RealVector.sub (xv, i * p + f)))

  fun permuteFeatures (p : int, g0 : Random.gen) : int array * Random.gen =
    let
      val arr = Array.tabulate (p, fn i => i)
      fun lp (i, g) =
        if i <= 0 then (arr, g)
        else
          let
            val (w, g') = Random.below (Word64.fromInt (i + 1)) g
            val j = Word64.toInt w
            val tmp = Array.sub (arr, i)
          in
            Array.update (arr, i, Array.sub (arr, j));
            Array.update (arr, j, tmp);
            lp (i - 1, g')
          end
    in
      lp (p - 1, g0)
    end

  fun partitionSamples (samples : int array, m : int, colF : RealVector.vector, thr : real)
      : int array * int array =
    let
      val cL = ref 0
      val () =
        let
          fun count i =
            if i >= m then ()
            else
              (if RealVector.sub (colF, Array.sub (samples, i)) <= thr then cL := !cL + 1 else ();
               count (i + 1))
        in
          count 0
        end
      val nl = !cL
      val nr = m - nl
      val leftArr = Array.array (nl, 0)
      val rightArr = Array.array (nr, 0)
      fun fill (i, il, ir) =
        if i >= m then ()
        else
          let val idx = Array.sub (samples, i)
          in
            if RealVector.sub (colF, idx) <= thr then
              (Array.update (leftArr, il, idx); fill (i + 1, il + 1, ir))
            else
              (Array.update (rightArr, ir, idx); fill (i + 1, il, ir + 1))
          end
      val () = fill (0, 0, 0)
    in
      (leftArr, rightArr)
    end

  (* ---- Classification CART Builder (Exact & ExtraTrees) ---- *)

  fun classImpurity (crit : class_criterion, cw : RealArray.array, wSum : real, k : int) : real =
    if wSum <= 0.0 then 0.0
    else
      case crit of
        Gini =>
          let
            fun lp (c, s) =
              if c >= k then Real.max (0.0, 1.0 - s)
              else
                let val p = RealArray.sub (cw, c) / wSum
                in lp (c + 1, s + p * p) end
          in
            lp (0, 0.0)
          end
      | _ =>
          let
            fun lp (c, s) =
              if c >= k then Real.max (0.0, s)
              else
                let val w = RealArray.sub (cw, c)
                in
                  if w <= 0.0 then lp (c + 1, s)
                  else
                    let val p = w / wSum
                    in lp (c + 1, s - p * (Math.ln p / ln2)) end
                end
          in
            lp (0, 0.0)
          end

  fun buildClassTree (criterion : class_criterion, cfg : tree_config, extraTrees : bool,
                      cols : RealVector.vector vector, yIdx : int vector,
                      weights : RealVector.vector, initSamples : int array,
                      nClasses : int, totalWeightOverride : real option) : cart_tree =
    let
      val effMaxDepth = validateTreeConfig cfg
      val p = Vector.length cols
      val kFeat = resolveMaxFeatures (#maxFeatures cfg, p)
      val minSplit = #minSamplesSplit cfg
      val minLeaf = #minSamplesLeaf cfg
      val minImpDec = #minImpurityDecrease cfg
      val minWFrac = #minWeightFractionLeaf cfg
      val rootWeight =
        case totalWeightOverride of
          SOME w => w
        | NONE =>
            let
              val m = Array.length initSamples
              fun lp (i, acc) =
                if i >= m then acc
                else lp (i + 1, acc + RealVector.sub (weights, Array.sub (initSamples, i)))
            in
              lp (0, 0.0)
            end
      val minWeightLeaf = minWFrac * rootWeight
      val buf = newTreeBuf nClasses

      fun buildNode (samples : int array, depth : int, g0 : Random.gen) : int * Random.gen =
        let
          val m = Array.length samples
          val cw = RealArray.array (nClasses, 0.0)
          fun accum (i, wSum) =
            if i >= m then wSum
            else
              let
                val idx = Array.sub (samples, i)
                val c = Vector.sub (yIdx, idx)
                val w = RealVector.sub (weights, idx)
              in
                RealArray.update (cw, c, RealArray.sub (cw, c) + w);
                accum (i + 1, wSum + w)
              end
          val nodeW = accum (0, 0.0)
          val nPosClasses =
            let
              fun cnt (c, acc) =
                if c >= nClasses then acc
                else if RealArray.sub (cw, c) > 0.0 then cnt (c + 1, acc + 1)
                else cnt (c + 1, acc)
            in
              cnt (0, 0)
            end
          val nodeImp = if nPosClasses <= 1 then 0.0 else classImpurity (criterion, cw, nodeW, nClasses)
          val u = allocNode (buf, nodeImp, m, nodeW, cw)
          val canSplit =
            depth < effMaxDepth
            andalso m >= minSplit
            andalso m >= 2 * minLeaf
            andalso nodeW > 0.0
            andalso nodeW >= 2.0 * minWeightLeaf
            andalso nPosClasses >= 2
            andalso nodeImp > 0.0
        in
          if not canSplit then (u, g0)
          else
            let
              val (featOrder, g1) = permuteFeatures (p, g0)
              val work = Array.tabulate (m, fn i => Array.sub (samples, i))
              val leftCW = RealArray.array (nClasses, 0.0)
              val rightCW = RealArray.array (nClasses, 0.0)
              val bestFeat = ref ~1
              val bestThr = ref 0.0
              val bestGain = ref 0.0

              fun evalFeatureExact (f : int) : bool =
                let
                  val colF = Vector.sub (cols, f)
                  val () =
                    let
                      fun copy i =
                        if i >= m then ()
                        else (Array.update (work, i, Array.sub (samples, i)); copy (i + 1))
                    in
                      copy 0
                    end
                  val () = sortIntArray (fn (a, b) =>
                    Real.compare (RealVector.sub (colF, a), RealVector.sub (colF, b))) work
                  val vMin = RealVector.sub (colF, Array.sub (work, 0))
                  val vMax = RealVector.sub (colF, Array.sub (work, m - 1))
                in
                  if vMax <= vMin then
                    false
                  else
                    let
                      fun initCW c =
                        if c >= nClasses then ()
                        else
                          (RealArray.update (leftCW, c, 0.0);
                           RealArray.update (rightCW, c, RealArray.sub (cw, c));
                           initCW (c + 1))
                      val () = initCW 0
                      fun scan (j, cL, cR, wL) =
                        if j >= m - 1 then ()
                        else
                          let
                            val idx = Array.sub (work, j)
                            val c = Vector.sub (yIdx, idx)
                            val w = RealVector.sub (weights, idx)
                            val wL' = wL + w
                            val wR' = Real.max (0.0, nodeW - wL')
                            val cL' = cL + 1
                            val cR' = cR - 1
                            val newLc = RealArray.sub (leftCW, c) + w
                            val () = RealArray.update (leftCW, c, newLc)
                            val () = RealArray.update (rightCW, c, Real.max (0.0, RealArray.sub (cw, c) - newLc))
                            val vCur = RealVector.sub (colF, idx)
                            val vNext = RealVector.sub (colF, Array.sub (work, j + 1))
                          in
                            if vNext > vCur
                               andalso cL' >= minLeaf andalso cR' >= minLeaf
                               andalso wL' > 0.0 andalso wR' > 0.0
                               andalso wL' >= minWeightLeaf andalso wR' >= minWeightLeaf then
                              let
                                val impL = classImpurity (criterion, leftCW, wL', nClasses)
                                val impR = classImpurity (criterion, rightCW, wR', nClasses)
                                val gain = nodeW * nodeImp - (wL' * impL + wR' * impR)
                              in
                                if gain > !bestGain then
                                  let
                                    val thr = safeMidpoint (vCur, vNext)
                                  in
                                    bestFeat := f;
                                    bestThr := thr;
                                    bestGain := gain
                                  end
                                else ()
                              end
                            else ();
                            scan (j + 1, cL', cR', wL')
                          end
                    in
                      scan (0, 0, m, 0.0);
                      true
                    end
                end

              fun evalFeatureExtra (f : int, g : Random.gen) : bool * Random.gen =
                let
                  val colF = Vector.sub (cols, f)
                  fun minMax (i, lo, hi) =
                    if i >= m then (lo, hi)
                    else
                      let val v = RealVector.sub (colF, Array.sub (samples, i))
                      in minMax (i + 1, Real.min (lo, v), Real.max (hi, v)) end
                  val firstV = RealVector.sub (colF, Array.sub (samples, 0))
                  val (vMin, vMax) = minMax (1, firstV, firstV)
                in
                  if vMax <= vMin then
                    (false, g)
                  else
                    let
                      val (uRand, g') = Random.real g
                      val thr = safeInterp (vMin, vMax, uRand)
                      fun initCW c =
                        if c >= nClasses then ()
                        else
                          (RealArray.update (leftCW, c, 0.0);
                           RealArray.update (rightCW, c, 0.0);
                           initCW (c + 1))
                      val () = initCW 0
                      fun part (i, cL, cR, wL, wR) =
                        if i >= m then (cL, cR, wL, wR)
                        else
                          let
                            val idx = Array.sub (samples, i)
                            val c = Vector.sub (yIdx, idx)
                            val w = RealVector.sub (weights, idx)
                          in
                            if RealVector.sub (colF, idx) <= thr then
                              (RealArray.update (leftCW, c, RealArray.sub (leftCW, c) + w);
                               part (i + 1, cL + 1, cR, wL + w, wR))
                            else
                              (RealArray.update (rightCW, c, RealArray.sub (rightCW, c) + w);
                               part (i + 1, cL, cR + 1, wL, wR + w))
                          end
                      val (cL, cR, wL, wR) = part (0, 0, 0, 0.0, 0.0)
                    in
                      if cL >= minLeaf andalso cR >= minLeaf
                         andalso wL > 0.0 andalso wR > 0.0
                         andalso wL >= minWeightLeaf andalso wR >= minWeightLeaf then
                        let
                          val impL = classImpurity (criterion, leftCW, wL, nClasses)
                          val impR = classImpurity (criterion, rightCW, wR, nClasses)
                          val gain = nodeW * nodeImp - (wL * impL + wR * impR)
                        in
                          if gain > !bestGain then
                            (bestFeat := f; bestThr := thr; bestGain := gain)
                          else ()
                        end
                      else ();
                      (true, g')
                    end
                end

              fun tryFeatures (fi : int, nEval : int, g : Random.gen) : Random.gen =
                if fi >= p orelse nEval >= kFeat then g
                else
                  let
                    val f = Array.sub (featOrder, fi)
                    val (nonConst, g') =
                      if extraTrees then evalFeatureExtra (f, g)
                      else (evalFeatureExact f, g)
                    val nEval' = if nonConst then nEval + 1 else nEval
                  in
                    tryFeatures (fi + 1, nEval', g')
                  end

              val g2 = tryFeatures (0, 0, g1)
              val gainThreshold = 1.0e~15 * nodeW * nodeImp
              val validImpDec =
                !bestFeat >= 0
                andalso !bestGain > gainThreshold
                andalso (!bestGain / Real.max (1.0e~300, rootWeight)) >= minImpDec - 1.0e~15
            in
              if not validImpDec then (u, g2)
              else
                let
                  val fBest = !bestFeat
                  val thrBest = !bestThr
                  val (leftArr, rightArr) =
                    partitionSamples (samples, m, Vector.sub (cols, fBest), thrBest)
                  val (gL, gR) = Random.split g2
                  val (lNode, _) = buildNode (leftArr, depth + 1, gL)
                  val (rNode, _) = buildNode (rightArr, depth + 1, gR)
                in
                  setSplit (buf, u, fBest, thrBest, lNode, rNode);
                  (u, g2)
                end
            end
        end

      val _ = buildNode (initSamples, 0, Random.fromSeed (#seed cfg))
    in
      freezeTreeBuf buf
    end

  (* ---- Regression CART Builder (Exact & ExtraTrees) ---- *)

  fun highestPow2 (n : int) : int =
    let
      fun lp p = if p * 2 <= n then lp (p * 2) else p
    in
      if n <= 1 then 1 else lp 1
    end

  fun bitAndPow2 (x : int) : int =
    Word.toInt (Word.andb (Word.fromInt x, Word.~ (Word.fromInt x)))

  fun bitAdd (bit : RealArray.array, n : int, idx : int, delta : real) : unit =
    let
      fun lp i =
        if i > n then ()
        else
          (RealArray.update (bit, i - 1, RealArray.sub (bit, i - 1) + delta);
           lp (i + bitAndPow2 i))
    in
      lp (idx + 1)
    end

  fun bitSum (bit : RealArray.array, idx : int) : real =
    let
      fun lp (i, acc) =
        if i <= 0 then acc
        else lp (i - bitAndPow2 i, acc + RealArray.sub (bit, i - 1))
    in
      lp (idx + 1, 0.0)
    end

  fun weightedMedianAndMae (samples : int array, yv : RealVector.vector,
                            weights : RealVector.vector, nodeW : real) : real * real =
    let
      val m = Array.length samples
      val sorted = Array.tabulate (m, fn i => Array.sub (samples, i))
      val () = sortIntArray (fn (a, b) =>
        Real.compare (RealVector.sub (yv, a), RealVector.sub (yv, b))) sorted
      val halfW = 0.5 * nodeW
      fun nextPosWeight k =
        if k >= m then NONE
        else
          let val idx = Array.sub (sorted, k)
          in
            if RealVector.sub (weights, idx) > 0.0 then SOME (RealVector.sub (yv, idx))
            else nextPosWeight (k + 1)
          end
      fun findMed (i, accW) =
        if i >= m - 1 then RealVector.sub (yv, Array.sub (sorted, m - 1))
        else
          let
            val idx = Array.sub (sorted, i)
            val wi = RealVector.sub (weights, idx)
            val accW' = accW + wi
          in
            if wi <= 0.0 then findMed (i + 1, accW)
            else if accW' > halfW then RealVector.sub (yv, idx)
            else if accW' >= halfW - 1.0e~15 * halfW then
              (case nextPosWeight (i + 1) of
                 SOME yNext => 0.5 * RealVector.sub (yv, idx) + 0.5 * yNext
               | NONE => RealVector.sub (yv, idx))
            else
              findMed (i + 1, accW')
          end
      val med = findMed (0, 0.0)
      fun sumMae (i, acc) =
        if i >= m then acc / Real.max (1.0e~300, nodeW)
        else
          let
            val idx = Array.sub (sorted, i)
            val w = RealVector.sub (weights, idx)
            val y = RealVector.sub (yv, idx)
          in
            sumMae (i + 1, acc + w * Real.abs (y - med))
          end
    in
      (med, sumMae (0, 0.0))
    end

  fun buildRegTree (criterion : reg_criterion, cfg : tree_config, extraTrees : bool,
                    cols : RealVector.vector vector, yv : RealVector.vector,
                    weights : RealVector.vector, initSamples : int array,
                    totalWeightOverride : real option) : cart_tree =
    let
      val effMaxDepth = validateTreeConfig cfg
      val p = Vector.length cols
      val nTotal = RealVector.length yv
      val kFeat = resolveMaxFeatures (#maxFeatures cfg, p)
      val minSplit = #minSamplesSplit cfg
      val minLeaf = #minSamplesLeaf cfg
      val minImpDec = #minImpurityDecrease cfg
      val minWFrac = #minWeightFractionLeaf cfg
      val rootWeight =
        case totalWeightOverride of
          SOME w => w
        | NONE =>
            let
              val m = Array.length initSamples
              fun lp (i, acc) =
                if i >= m then acc
                else lp (i + 1, acc + RealVector.sub (weights, Array.sub (initSamples, i)))
            in
              lp (0, 0.0)
            end
      val minWeightLeaf = minWFrac * rootWeight
      val buf = newTreeBuf 1
      val globalYRank =
        case criterion of
          AbsoluteError => Array.array (nTotal, 0)
        | _ => Array.array (0, 0)

      fun nodeStats (samples : int array) : real * real * real * real * bool * int =
        let
          val m = Array.length samples
          fun sumWY (i, wSum, wySum, hasY, yMin, yMax, posY) =
            if i >= m then (wSum, wySum, hasY andalso yMax > yMin, posY)
            else
              let
                val idx = Array.sub (samples, i)
                val w = RealVector.sub (weights, idx)
                val y = RealVector.sub (yv, idx)
              in
                if w > 0.0 then
                  let
                    val (lo, hi) =
                      if hasY then (Real.min (yMin, y), Real.max (yMax, y))
                      else (y, y)
                    val posY' = if y > 0.0 then posY + 1 else posY
                  in
                    sumWY (i + 1, wSum + w, wySum + w * y, true, lo, hi, posY')
                  end
                else
                  sumWY (i + 1, wSum, wySum, hasY, yMin, yMax, posY)
              end
          val (nodeW, sumWYVal, hasVaryingY, nodePosY) = sumWY (0, 0.0, 0.0, false, 0.0, 0.0, 0)
        in
          case criterion of
            AbsoluteError =>
              let val (med, maeImp) = weightedMedianAndMae (samples, yv, weights, nodeW)
              in (nodeW, med, maeImp, sumWYVal, hasVaryingY, nodePosY) end
          | PoissonCrit =>
              let
                val yBar = if nodeW > 0.0 then sumWYVal / nodeW else 0.0
                fun sumDev (i, acc) =
                  if i >= m then
                    if nodeW > 0.0 then Real.max (0.0, acc / nodeW) else 0.0
                  else
                    let
                      val idx = Array.sub (samples, i)
                      val w = RealVector.sub (weights, idx)
                      val y = RealVector.sub (yv, idx)
                      val term =
                        if y <= 0.0 then yBar
                        else if yBar <= 0.0 then 0.0
                        else y * Math.ln (y / yBar) - (y - yBar)
                    in
                      sumDev (i + 1, acc + w * term)
                    end
              in
                (nodeW, yBar, sumDev (0, 0.0), sumWYVal, hasVaryingY, nodePosY)
              end
          | _ =>
              let
                val yBar = if nodeW > 0.0 then sumWYVal / nodeW else 0.0
                fun sumSq (i, acc) =
                  if i >= m then
                    if nodeW > 0.0 then Real.max (0.0, acc / nodeW) else 0.0
                  else
                    let
                      val idx = Array.sub (samples, i)
                      val w = RealVector.sub (weights, idx)
                      val d = RealVector.sub (yv, idx) - yBar
                    in
                      sumSq (i + 1, acc + w * d * d)
                    end
              in
                (nodeW, yBar, sumSq (0, 0.0), sumWYVal, hasVaryingY, nodePosY)
              end
        end

      fun buildNode (samples : int array, depth : int, g0 : Random.gen) : int * Random.gen =
        let
          val m = Array.length samples
          val (nodeW, nodeVal, nodeImp, nodeSumWY, hasVaryingY, nodePosY) = nodeStats samples
          val valArr = RealArray.array (1, nodeVal)
          val u = allocNode (buf, nodeImp, m, nodeW, valArr)
          val canSplit =
            depth < effMaxDepth
            andalso m >= minSplit
            andalso m >= 2 * minLeaf
            andalso nodeW > 0.0
            andalso nodeW >= 2.0 * minWeightLeaf
            andalso hasVaryingY
            andalso nodeImp > 0.0
        in
          if not canSplit then (u, g0)
          else
            let
              val (featOrder, g1) = permuteFeatures (p, g0)
              val work = Array.tabulate (m, fn i => Array.sub (samples, i))
              val bestFeat = ref ~1
              val bestThr = ref 0.0
              val bestGain = ref 0.0

              (* Prebuild compressed y-ranks and total BIT once per node for AbsoluteError exact scan *)
              val maeCtxOpt =
                case (criterion, extraTrees) of
                  (AbsoluteError, false) =>
                    let
                      val ySorted = Array.tabulate (m, fn i => Array.sub (samples, i))
                      val () = sortIntArray (fn (a, b) =>
                        Real.compare (RealVector.sub (yv, a), RealVector.sub (yv, b))) ySorted
                      val uniqListRev = ref [RealVector.sub (yv, Array.sub (ySorted, 0))]
                      val () = Array.update (globalYRank, Array.sub (ySorted, 0), 0)
                      fun compress (i, curR, prevY) =
                        if i >= m then curR + 1
                        else
                          let
                            val idx = Array.sub (ySorted, i)
                            val yi = RealVector.sub (yv, idx)
                          in
                            if yi > prevY then
                              (uniqListRev := yi :: !uniqListRev;
                               Array.update (globalYRank, idx, curR + 1);
                               compress (i + 1, curR + 1, yi))
                            else
                              (Array.update (globalYRank, idx, curR);
                               compress (i + 1, curR, prevY))
                          end
                      val nUniq = compress (1, 0, RealVector.sub (yv, Array.sub (ySorted, 0)))
                      val uniqY = RealVector.fromList (List.rev (!uniqListRev))
                      val totBitW = RealArray.array (nUniq, 0.0)
                      val totBitWY = RealArray.array (nUniq, 0.0)
                      fun fillTot i =
                        if i >= m then ()
                        else
                          let
                            val idx = Array.sub (ySorted, i)
                            val r = Array.sub (globalYRank, idx)
                            val w = RealVector.sub (weights, idx)
                          in
                            bitAdd (totBitW, nUniq, r, w);
                            bitAdd (totBitWY, nUniq, r, w * RealVector.sub (yv, idx));
                            fillTot (i + 1)
                          end
                      val () = fillTot 0
                      val pow2 = highestPow2 nUniq
                    in
                      SOME (nUniq, pow2, uniqY, totBitW, totBitWY)
                    end
                | _ => NONE

              fun evalFeatureExact (f : int) : bool =
                let
                  val colF = Vector.sub (cols, f)
                  val () =
                    let
                      fun copy i =
                        if i >= m then ()
                        else (Array.update (work, i, Array.sub (samples, i)); copy (i + 1))
                    in
                      copy 0
                    end
                  val () = sortIntArray (fn (a, b) =>
                    Real.compare (RealVector.sub (colF, a), RealVector.sub (colF, b))) work
                  val vMin = RealVector.sub (colF, Array.sub (work, 0))
                  val vMax = RealVector.sub (colF, Array.sub (work, m - 1))
                in
                  if vMax <= vMin then
                    false
                  else
                    case criterion of
                      AbsoluteError =>
                        let
                          val (nUniq, pow2, uniqY, totBitW, totBitWY) = valOf maeCtxOpt
                          val leftBitW = RealArray.array (nUniq, 0.0)
                          val leftBitWY = RealArray.array (nUniq, 0.0)
                          fun sideMae (isLeft : bool, wSide : real, wySide : real) : real =
                            let
                              val halfW = 0.5 * wSide
                              fun lift (step, pos, acc) =
                                if step <= 0 then pos
                                else
                                  let val nxt = pos + step
                                  in
                                    if nxt <= nUniq then
                                      let
                                        val bw =
                                          if isLeft then RealArray.sub (leftBitW, nxt - 1)
                                          else RealArray.sub (totBitW, nxt - 1) - RealArray.sub (leftBitW, nxt - 1)
                                      in
                                        if acc + bw < halfW then
                                          lift (step div 2, nxt, acc + bw)
                                        else
                                          lift (step div 2, pos, acc)
                                      end
                                    else
                                      lift (step div 2, pos, acc)
                                  end
                              val r = Int.min (nUniq - 1, lift (pow2, 0, 0.0))
                              val med = RealVector.sub (uniqY, r)
                              val prefW =
                                if isLeft then bitSum (leftBitW, r)
                                else bitSum (totBitW, r) - bitSum (leftBitW, r)
                              val prefWY =
                                if isLeft then bitSum (leftBitWY, r)
                                else bitSum (totBitWY, r) - bitSum (leftBitWY, r)
                            in
                              Real.max (0.0,
                                (med * prefW - prefWY) + ((wySide - prefWY) - med * (wSide - prefW)))
                            end
                          fun scan (j, cL, cR, wL, wyL) =
                            if j >= m - 1 then ()
                            else
                              let
                                val idx = Array.sub (work, j)
                                val r = Array.sub (globalYRank, idx)
                                val w = RealVector.sub (weights, idx)
                                val wy = w * RealVector.sub (yv, idx)
                                val () = bitAdd (leftBitW, nUniq, r, w)
                                val () = bitAdd (leftBitWY, nUniq, r, wy)
                                val wL' = wL + w
                                val wR' = Real.max (0.0, nodeW - wL')
                                val wyL' = wyL + wy
                                val cL' = cL + 1
                                val cR' = cR - 1
                                val vCur = RealVector.sub (colF, idx)
                                val vNext = RealVector.sub (colF, Array.sub (work, j + 1))
                              in
                                if vNext > vCur
                                   andalso cL' >= minLeaf andalso cR' >= minLeaf
                                   andalso wL' > 0.0 andalso wR' > 0.0
                                   andalso wL' >= minWeightLeaf andalso wR' >= minWeightLeaf then
                                  let
                                    val maeL = sideMae (true, wL', wyL')
                                    val maeR = sideMae (false, wR', nodeSumWY - wyL')
                                    val gain = nodeW * nodeImp - (maeL + maeR)
                                  in
                                    if gain > !bestGain then
                                      let
                                        val thr = safeMidpoint (vCur, vNext)
                                      in
                                        bestFeat := f;
                                        bestThr := thr;
                                        bestGain := gain
                                      end
                                    else ()
                                  end
                                else ();
                                scan (j + 1, cL', cR', wL', wyL')
                              end
                        in
                          scan (0, 0, m, 0.0, 0.0);
                          true
                        end
                    | PoissonCrit =>
                        let
                          val nodeLogMean = if nodeVal > 0.0 then Math.ln nodeVal else 0.0
                          fun scan (j, cL, cR, wL, wyL, posL) =
                            if j >= m - 1 then ()
                            else
                              let
                                val idx = Array.sub (work, j)
                                val w = RealVector.sub (weights, idx)
                                val y = RealVector.sub (yv, idx)
                                val wy = w * y
                                val wL' = wL + w
                                val wR' = Real.max (0.0, nodeW - wL')
                                val wyL' = wyL + wy
                                val wyR' = Real.max (0.0, nodeSumWY - wyL')
                                val posL' = if w > 0.0 andalso y > 0.0 then posL + 1 else posL
                                val posR' = nodePosY - posL'
                                val cL' = cL + 1
                                val cR' = cR - 1
                                val vCur = RealVector.sub (colF, idx)
                                val vNext = RealVector.sub (colF, Array.sub (work, j + 1))
                              in
                                if vNext > vCur
                                   andalso cL' >= minLeaf andalso cR' >= minLeaf
                                   andalso wL' > 0.0 andalso wR' > 0.0
                                   andalso wL' >= minWeightLeaf andalso wR' >= minWeightLeaf
                                   andalso posL' > 0 andalso posR' > 0
                                   andalso wyL' > 0.0 andalso wyR' > 0.0 andalso nodeVal > 0.0 then
                                  let
                                    val gain =
                                      wyL' * Math.ln (wyL' / wL')
                                      + wyR' * Math.ln (wyR' / wR')
                                      - nodeSumWY * nodeLogMean
                                  in
                                    if gain > !bestGain then
                                      let
                                        val thr = safeMidpoint (vCur, vNext)
                                      in
                                        bestFeat := f;
                                        bestThr := thr;
                                        bestGain := gain
                                      end
                                    else ()
                                  end
                                else ();
                                scan (j + 1, cL', cR', wL', wyL', posL')
                              end
                        in
                          scan (0, 0, m, 0.0, 0.0, 0);
                          true
                        end
                    | _ =>
                        let
                          fun scan (j, cL, cR, wL, sL) =
                            if j >= m - 1 then ()
                            else
                              let
                                val idx = Array.sub (work, j)
                                val w = RealVector.sub (weights, idx)
                                val sL' = sL + w * (RealVector.sub (yv, idx) - nodeVal)
                                val wL' = wL + w
                                val wR' = Real.max (0.0, nodeW - wL')
                                val cL' = cL + 1
                                val cR' = cR - 1
                                val vCur = RealVector.sub (colF, idx)
                                val vNext = RealVector.sub (colF, Array.sub (work, j + 1))
                              in
                                if vNext > vCur
                                   andalso cL' >= minLeaf andalso cR' >= minLeaf
                                   andalso wL' > 0.0 andalso wR' > 0.0
                                   andalso wL' >= minWeightLeaf andalso wR' >= minWeightLeaf then
                                  let
                                    val gain = (sL' * sL' * nodeW) / (wL' * wR')
                                  in
                                    if gain > !bestGain then
                                      let
                                        val thr = safeMidpoint (vCur, vNext)
                                      in
                                        bestFeat := f;
                                        bestThr := thr;
                                        bestGain := gain
                                      end
                                    else ()
                                  end
                                else ();
                                scan (j + 1, cL', cR', wL', sL')
                              end
                        in
                          scan (0, 0, m, 0.0, 0.0);
                          true
                        end
                end

              fun evalFeatureExtra (f : int, g : Random.gen) : bool * Random.gen =
                let
                  val colF = Vector.sub (cols, f)
                  fun minMax (i, lo, hi) =
                    if i >= m then (lo, hi)
                    else
                      let val v = RealVector.sub (colF, Array.sub (samples, i))
                      in minMax (i + 1, Real.min (lo, v), Real.max (hi, v)) end
                  val firstV = RealVector.sub (colF, Array.sub (samples, 0))
                  val (vMin, vMax) = minMax (1, firstV, firstV)
                in
                  if vMax <= vMin then
                    (false, g)
                  else
                    let
                      val (uRand, g') = Random.real g
                      val thr = safeInterp (vMin, vMax, uRand)
                      fun partStats (i, cL, cR, wL, wR, wyL, wyR, posL, posR) =
                        if i >= m then (cL, cR, wL, wR, wyL, wyR, posL, posR)
                        else
                          let
                            val idx = Array.sub (samples, i)
                            val w = RealVector.sub (weights, idx)
                            val y = RealVector.sub (yv, idx)
                            val wy = w * y
                            val isPos = if w > 0.0 andalso y > 0.0 then 1 else 0
                          in
                            if RealVector.sub (colF, idx) <= thr then
                              partStats (i + 1, cL + 1, cR, wL + w, wR, wyL + wy, wyR, posL + isPos, posR)
                            else
                              partStats (i + 1, cL, cR + 1, wL, wR + w, wyL, wyR + wy, posL, posR + isPos)
                          end
                      val (cL, cR, wL, wR, wyL, wyR, posL, posR) =
                        partStats (0, 0, 0, 0.0, 0.0, 0.0, 0.0, 0, 0)
                    in
                      if cL >= minLeaf andalso cR >= minLeaf
                         andalso wL > 0.0 andalso wR > 0.0
                         andalso wL >= minWeightLeaf andalso wR >= minWeightLeaf then
                        let
                          val gain =
                            case criterion of
                              AbsoluteError =>
                                let
                                  val (leftArr, rightArr) = partitionSamples (samples, m, colF, thr)
                                  val (_, maeL) = weightedMedianAndMae (leftArr, yv, weights, wL)
                                  val (_, maeR) = weightedMedianAndMae (rightArr, yv, weights, wR)
                                in
                                  nodeW * nodeImp - (wL * maeL + wR * maeR)
                                end
                            | PoissonCrit =>
                                if posL > 0 andalso posR > 0 andalso wyL > 0.0 andalso wyR > 0.0 andalso nodeVal > 0.0 then
                                  wyL * Math.ln (wyL / wL) + wyR * Math.ln (wyR / wR)
                                  - nodeSumWY * Math.ln nodeVal
                                else 0.0
                            | _ =>
                                let
                                  val sL = wyL - wL * nodeVal
                                in
                                  (sL * sL * nodeW) / (wL * wR)
                                end
                        in
                          if gain > !bestGain then
                            (bestFeat := f; bestThr := thr; bestGain := gain)
                          else ()
                        end
                      else ();
                      (true, g')
                    end
                end

              fun tryFeatures (fi : int, nEval : int, g : Random.gen) : Random.gen =
                if fi >= p orelse nEval >= kFeat then g
                else
                  let
                    val f = Array.sub (featOrder, fi)
                    val (nonConst, g') =
                      if extraTrees then evalFeatureExtra (f, g)
                      else (evalFeatureExact f, g)
                    val nEval' = if nonConst then nEval + 1 else nEval
                  in
                    tryFeatures (fi + 1, nEval', g')
                  end

              val g2 = tryFeatures (0, 0, g1)
              val gainThreshold = 1.0e~15 * nodeW * nodeImp
              val validImpDec =
                !bestFeat >= 0
                andalso !bestGain > gainThreshold
                andalso (!bestGain / Real.max (1.0e~300, rootWeight)) >= minImpDec - 1.0e~15
            in
              if not validImpDec then (u, g2)
              else
                let
                  val fBest = !bestFeat
                  val thrBest = !bestThr
                  val (leftArr, rightArr) =
                    partitionSamples (samples, m, Vector.sub (cols, fBest), thrBest)
                  val (gL, gR) = Random.split g2
                  val (lNode, _) = buildNode (leftArr, depth + 1, gL)
                  val (rNode, _) = buildNode (rightArr, depth + 1, gR)
                in
                  setSplit (buf, u, fBest, thrBest, lNode, rNode);
                  (u, g2)
                end
            end
        end

      val _ = buildNode (initSamples, 0, Random.fromSeed (#seed cfg))
    in
      freezeTreeBuf buf
    end

  (* ---- Prediction & MDI Importances over cart_tree ---- *)

  fun traverseLeaf (t : cart_tree, xv : RealVector.vector, rowBase : int) : int =
    let
      val featV = #feature t
      val thrV = #threshold t
      val leftV = #leftChild t
      val rightV = #rightChild t
      fun go u =
        let val lc = Vector.sub (leftV, u)
        in
          if lc = leafSentinel then u
          else
            let
              val f = Vector.sub (featV, u)
              val v = RealVector.sub (xv, rowBase + f)
            in
              if v <= RealVector.sub (thrV, u) then go lc
              else go (Vector.sub (rightV, u))
            end
        end
    in
      go 0
    end

  fun predictTreeProba (t : cart_tree, nFeatures : int, nClasses : int, x : Tensor.f64)
      : int * RealVector.vector =
    let
      val (m, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        if p <> nFeatures then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString nFeatures ^ " features, got " ^ Int.toString p)
        else ()
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val valRv = Tensor.toRealVector (Tensor.contiguous (#value t))
      val out = RealArray.array (m * nClasses, 0.0)
      val invK = 1.0 / Real.fromInt nClasses
      fun fillRow r =
        if r >= m then ()
        else
          let
            val leaf = traverseLeaf (t, xv, r * p)
            val vBase = leaf * nClasses
            val oBase = r * nClasses
            fun sumRow (c, acc) =
              if c >= nClasses then acc
              else sumRow (c + 1, acc + Real.max (0.0, RealVector.sub (valRv, vBase + c)))
            val s = sumRow (0, 0.0)
            fun norm c =
              if c >= nClasses then ()
              else
                (RealArray.update (out, oBase + c,
                   if s <= 0.0 then invK
                   else Real.max (0.0, RealVector.sub (valRv, vBase + c)) / s);
                 norm (c + 1))
          in
            norm 0;
            fillRow (r + 1)
          end
      val () = fillRow 0
    in
      (m, RealArray.vector out)
    end

  fun argmaxClasses (classes : Tensor.i64, probaRv : RealVector.vector, m : int, nClasses : int) : Tensor.i64 =
    let
      val cv = Tensor.toVector classes
      val out = Vector.tabulate (m, fn r =>
        let
          val base = r * nClasses
          fun best (c, bc, bv) =
            if c >= nClasses then Vector.sub (cv, bc)
            else
              let val v = RealVector.sub (probaRv, base + c)
              in if v > bv then best (c + 1, c, v) else best (c + 1, bc, bv) end
        in
          best (1, 0, RealVector.sub (probaRv, base))
        end)
    in
      Tensor.fromVector TensorDtype.i64 ([m], out)
    end

  fun predictTreeReg (t : cart_tree, nFeatures : int, x : Tensor.f64) : int * RealVector.vector =
    let
      val (m, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        if p <> nFeatures then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString nFeatures ^ " features, got " ^ Int.toString p)
        else ()
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val valRv = Tensor.toRealVector (Tensor.contiguous (#value t))
      val out = RealVector.tabulate (m, fn r =>
        let val leaf = traverseLeaf (t, xv, r * p)
        in RealVector.sub (valRv, leaf) end)
    in
      (m, out)
    end

  fun treeImportancesRaw (t : cart_tree, nFeatures : int) : RealArray.array =
    let
      val impAcc = RealArray.array (nFeatures, 0.0)
      val featV = #feature t
      val leftV = #leftChild t
      val rightV = #rightChild t
      val impV = #impurity t
      val wsV = #weightedSamples t
      val rootW = RealVector.sub (wsV, 0)
    in
      if rootW <= 0.0 then impAcc
      else
        let
          fun dfs u =
            let val lc = Vector.sub (leftV, u)
            in
              if lc <> leafSentinel then
                let
                  val rc = Vector.sub (rightV, u)
                  val f = Vector.sub (featV, u)
                  val dec =
                    RealVector.sub (wsV, u) * RealVector.sub (impV, u)
                    - RealVector.sub (wsV, lc) * RealVector.sub (impV, lc)
                    - RealVector.sub (wsV, rc) * RealVector.sub (impV, rc)
                  val contrib = Real.max (0.0, dec / rootW)
                in
                  RealArray.update (impAcc, f, RealArray.sub (impAcc, f) + contrib);
                  dfs lc;
                  dfs rc
                end
              else ()
            end
          val () = dfs 0
          fun sumArr (f, acc) =
            if f >= nFeatures then acc else sumArr (f + 1, acc + RealArray.sub (impAcc, f))
          val s = sumArr (0, 0.0)
          val () =
            if s > 0.0 then
              let
                fun norm f =
                  if f >= nFeatures then ()
                  else (RealArray.update (impAcc, f, RealArray.sub (impAcc, f) / s); norm (f + 1))
              in
                norm 0
              end
            else ()
        in
          impAcc
        end
    end

  fun forestImportances (trees : cart_tree vector, nFeatures : int) : Tensor.f64 =
    let
      val nTrees = Vector.length trees
      val acc = RealArray.array (nFeatures, 0.0)
      fun addTree tIdx =
        if tIdx >= nTrees then ()
        else
          let
            val impT = treeImportancesRaw (Vector.sub (trees, tIdx), nFeatures)
            fun addF f =
              if f >= nFeatures then ()
              else (RealArray.update (acc, f, RealArray.sub (acc, f) + RealArray.sub (impT, f)); addF (f + 1))
          in
            addF 0;
            addTree (tIdx + 1)
          end
      val () = addTree 0
      fun sumArr (f, s) = if f >= nFeatures then s else sumArr (f + 1, s + RealArray.sub (acc, f))
      val tot = sumArr (0, 0.0)
      val out =
        RealVector.tabulate (nFeatures, fn f =>
          if tot > 0.0 then RealArray.sub (acc, f) / tot else 0.0)
    in
      Tensor.fromRealVector ([nFeatures], out)
    end

  (* ---- Decision Tree Classifier & Regressor ---- *)

  fun prepareClassInputs (x : Tensor.f64, y : Tensor.i64, wOpt : Tensor.f64 option) =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val wT = MlMatrix.validateWeights (n, wOpt)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val cols = extractColumns (xv, n, p)
      val cv = Tensor.toVector classes
      val nClasses = Vector.length cv
      val yv = Tensor.toVector y
      val yIdx = Vector.tabulate (n, fn i => bsearchI64 (cv, Vector.sub (yv, i)))
      val weights = Tensor.toRealVector wT
      val initSamples = Array.tabulate (n, fn i => i)
    in
      (n, p, classes, nClasses, cols, yIdx, weights, initSamples)
    end

  fun fitDtClassifier {criterion, config} {x, y, sampleWeight} : dt_classifier =
    let
      val _ = validateTreeConfig config
      val (_, p, classes, nClasses, cols, yIdx, weights, initSamples) =
        prepareClassInputs (x, y, sampleWeight)
      val rawTree = buildClassTree (criterion, config, false, cols, yIdx, weights, initSamples, nClasses, NONE)
      val finalTree =
        if #ccpAlpha config > 0.0 then
          #pruned (computeCcpPathAndPrune (rawTree, nClasses, SOME (#ccpAlpha config)))
        else
          rawTree
    in
      {classes = classes, nFeatures = p, tree = finalTree}
    end

  fun predictProbaDt (model : dt_classifier) (x : Tensor.f64) : Tensor.f64 =
    let
      val nClasses = Tensor.size (#classes model)
      val (m, probaRv) = predictTreeProba (#tree model, #nFeatures model, nClasses, x)
    in
      Tensor.fromRealVector ([m, nClasses], probaRv)
    end

  fun predictDtClassifier (model : dt_classifier) (x : Tensor.f64) : Tensor.i64 =
    let
      val nClasses = Tensor.size (#classes model)
      val (m, probaRv) = predictTreeProba (#tree model, #nFeatures model, nClasses, x)
    in
      argmaxClasses (#classes model, probaRv, m, nClasses)
    end

  fun dtClassifierTree (model : dt_classifier) =
    {classes = #classes model, nFeatures = #nFeatures model, tree = #tree model}

  fun dtClassifierImportances (model : dt_classifier) : Tensor.f64 =
    let
      val imp = treeImportancesRaw (#tree model, #nFeatures model)
    in
      Tensor.fromRealVector ([#nFeatures model], RealArray.vector imp)
    end

  fun ccpPruningPathClassifier {criterion, config} (x : Tensor.f64, y : Tensor.i64)
      : {ccpAlphas : Tensor.f64, impurities : Tensor.f64} =
    let
      val _ = validateTreeConfig config
      val (_, _, _, nClasses, cols, yIdx, weights, initSamples) =
        prepareClassInputs (x, y, NONE)
      val cfgNoPrune = {
        maxDepth = #maxDepth config,
        minSamplesSplit = #minSamplesSplit config,
        minSamplesLeaf = #minSamplesLeaf config,
        minWeightFractionLeaf = #minWeightFractionLeaf config,
        maxFeatures = #maxFeatures config,
        minImpurityDecrease = #minImpurityDecrease config,
        ccpAlpha = 0.0,
        seed = #seed config
      }
      val rawTree = buildClassTree (criterion, cfgNoPrune, false, cols, yIdx, weights, initSamples, nClasses, NONE)
      val {ccpAlphas, impurities, ...} = computeCcpPathAndPrune (rawTree, nClasses, NONE)
    in
      {ccpAlphas = ccpAlphas, impurities = impurities}
    end

  fun fromDtClassifierSpec {classes, nFeatures, tree} : dt_classifier =
    let
      val k = validateClassesTensor classes
      val _ = validateCartTree (nFeatures, SOME k, tree)
    in
      {classes = Tensor.contiguous classes, nFeatures = nFeatures, tree = tree}
    end

  fun prepareRegInputs (criterion : reg_criterion, x : Tensor.f64, y : Tensor.f64, wOpt : Tensor.f64 option) =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val yv = Tensor.toRealVector (Tensor.contiguous y)
      val () =
        case criterion of
          PoissonCrit =>
            let
              fun chk i =
                if i >= n then ()
                else if RealVector.sub (yv, i) < 0.0 then
                  MlError.fail (MlError.InvalidInput,
                    "PoissonCrit requires non-negative target values")
                else chk (i + 1)
            in
              chk 0
            end
        | _ => ()
      val wT = MlMatrix.validateWeights (n, wOpt)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val cols = extractColumns (xv, n, p)
      val weights = Tensor.toRealVector wT
      val initSamples = Array.tabulate (n, fn i => i)
    in
      (n, p, cols, yv, weights, initSamples)
    end

  fun fitDtRegressor {criterion, config} {x, y, sampleWeight} : dt_regressor =
    let
      val _ = validateTreeConfig config
      val (_, p, cols, yv, weights, initSamples) = prepareRegInputs (criterion, x, y, sampleWeight)
      val rawTree = buildRegTree (criterion, config, false, cols, yv, weights, initSamples, NONE)
      val finalTree =
        if #ccpAlpha config > 0.0 then
          #pruned (computeCcpPathAndPrune (rawTree, 1, SOME (#ccpAlpha config)))
        else
          rawTree
    in
      {nFeatures = p, tree = finalTree}
    end

  fun predictDtRegressor (model : dt_regressor) (x : Tensor.f64) : Tensor.f64 =
    let
      val (m, outRv) = predictTreeReg (#tree model, #nFeatures model, x)
    in
      Tensor.fromRealVector ([m], outRv)
    end

  fun dtRegressorTree (model : dt_regressor) =
    {nFeatures = #nFeatures model, tree = #tree model}

  fun dtRegressorImportances (model : dt_regressor) : Tensor.f64 =
    let
      val imp = treeImportancesRaw (#tree model, #nFeatures model)
    in
      Tensor.fromRealVector ([#nFeatures model], RealArray.vector imp)
    end

  fun ccpPruningPathRegressor {criterion, config} (x : Tensor.f64, y : Tensor.f64)
      : {ccpAlphas : Tensor.f64, impurities : Tensor.f64} =
    let
      val _ = validateTreeConfig config
      val (_, _, cols, yv, weights, initSamples) = prepareRegInputs (criterion, x, y, NONE)
      val cfgNoPrune = {
        maxDepth = #maxDepth config,
        minSamplesSplit = #minSamplesSplit config,
        minSamplesLeaf = #minSamplesLeaf config,
        minWeightFractionLeaf = #minWeightFractionLeaf config,
        maxFeatures = #maxFeatures config,
        minImpurityDecrease = #minImpurityDecrease config,
        ccpAlpha = 0.0,
        seed = #seed config
      }
      val rawTree = buildRegTree (criterion, cfgNoPrune, false, cols, yv, weights, initSamples, NONE)
      val {ccpAlphas, impurities, ...} = computeCcpPathAndPrune (rawTree, 1, NONE)
    in
      {ccpAlphas = ccpAlphas, impurities = impurities}
    end

  fun fromDtRegressorSpec {nFeatures, tree} : dt_regressor =
    let
      val _ = validateCartTree (nFeatures, SOME 1, tree)
    in
      {nFeatures = nFeatures, tree = tree}
    end

  (* ---- Bootstrap Helper for Forests ---- *)

  fun makeBootstrapSample (n : int, maxSamplesOpt : real option,
                           baseWeights : RealVector.vector option, g0 : Random.gen)
      : int array * RealVector.vector * bool array * Random.gen =
    let
      val nSub =
        case maxSamplesOpt of
          NONE => n
        | SOME s => Int.max (1, Int.min (n, Real.round (s * Real.fromInt n)))
      val counts = Array.array (n, 0)
      fun draw (i, g) =
        if i >= nSub then g
        else
          let
            val (w, g') = Random.below (Word64.fromInt n) g
            val idx = Word64.toInt w
          in
            Array.update (counts, idx, Array.sub (counts, idx) + 1);
            draw (i + 1, g')
          end
      val g1 = draw (0, g0)
      val inBagRev = ref ([] : int list)
      val isInBag = Array.array (n, false)
      val () =
        let
          fun collect i =
            if i >= n then ()
            else
              let val c = Array.sub (counts, i)
              in
                if c > 0 then (Array.update (isInBag, i, true); inBagRev := i :: !inBagRev)
                else ();
                collect (i + 1)
              end
        in
          collect 0
        end
      val inBag = Array.fromList (List.rev (!inBagRev))
      val weights =
        case baseWeights of
          NONE => RealVector.tabulate (n, fn i => Real.fromInt (Array.sub (counts, i)))
        | SOME bw => RealVector.tabulate (n, fn i => Real.fromInt (Array.sub (counts, i)) * RealVector.sub (bw, i))
    in
      (inBag, weights, isInBag, g1)
    end

  fun treeWithSeed (cfg : tree_config, seed : Word64.word) : tree_config =
    {
      maxDepth = #maxDepth cfg,
      minSamplesSplit = #minSamplesSplit cfg,
      minSamplesLeaf = #minSamplesLeaf cfg,
      minWeightFractionLeaf = #minWeightFractionLeaf cfg,
      maxFeatures = #maxFeatures cfg,
      minImpurityDecrease = #minImpurityDecrease cfg,
      ccpAlpha = #ccpAlpha cfg,
      seed = seed
    }

  (* ---- Random Forest & Extra-Trees Classifiers ---- *)

  fun fitForestClassifier (criterion : class_criterion, cfg : forest_config, extraTrees : bool)
                          (x : Tensor.f64, y : Tensor.i64, wOpt : Tensor.f64 option)
      : Tensor.i64 * int * cart_tree vector * real option =
    let
      val nEst = validateForestConfig cfg
      val (n, p, classes, nClasses, cols, yIdx, baseWeights, allSamples) =
        prepareClassInputs (x, y, wOpt)
      val bootBaseW = Option.map (fn _ => baseWeights) wOpt
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val treeCfgBase = #tree cfg
      val trackOob = #oobScore cfg andalso #bootstrap cfg
      val oobProbaSum = if trackOob then RealArray.array (n * nClasses, 0.0) else RealArray.array (0, 0.0)
      val oobCount = if trackOob then Array.array (n, 0) else Array.array (0, 0)

      fun buildAll (tIdx, g, accRev) =
        if tIdx >= nEst then Vector.fromList (List.rev accRev)
        else
          let
            val (tSeedW, g1) = Random.word64 g
            val (bootSeedW, g2) = Random.word64 g1
            val tCfg = treeWithSeed (treeCfgBase, tSeedW)
            val (samples, wVec, isInBagOpt) =
              if #bootstrap cfg then
                let val (sb, wv, inB, _) = makeBootstrapSample (n, #maxSamples cfg, bootBaseW, Random.fromSeed bootSeedW)
                in (sb, wv, SOME inB) end
              else
                (Array.tabulate (n, fn i => Array.sub (allSamples, i)), baseWeights, NONE)
            val rawTree = buildClassTree (criterion, tCfg, extraTrees, cols, yIdx, wVec, samples, nClasses, NONE)
            val finalTree =
              if #ccpAlpha tCfg > 0.0 then
                #pruned (computeCcpPathAndPrune (rawTree, nClasses, SOME (#ccpAlpha tCfg)))
              else
                rawTree
            val () =
              case (trackOob, isInBagOpt) of
                (true, SOME inBag) =>
                  let
                    val valRv = Tensor.toRealVector (Tensor.contiguous (#value finalTree))
                    fun updOob r =
                      if r >= n then ()
                      else if Array.sub (inBag, r) then updOob (r + 1)
                      else
                        let
                          val leaf = traverseLeaf (finalTree, xv, r * p)
                          val vBase = leaf * nClasses
                          val oBase = r * nClasses
                          fun sumC (c, s) =
                            if c >= nClasses then s
                            else sumC (c + 1, s + Real.max (0.0, RealVector.sub (valRv, vBase + c)))
                          val s = sumC (0, 0.0)
                          fun addP c =
                            if c >= nClasses then ()
                            else
                              let
                                val prob =
                                  if s <= 0.0 then 1.0 / Real.fromInt nClasses
                                  else Real.max (0.0, RealVector.sub (valRv, vBase + c)) / s
                              in
                                RealArray.update (oobProbaSum, oBase + c,
                                  RealArray.sub (oobProbaSum, oBase + c) + prob);
                                addP (c + 1)
                              end
                        in
                          Array.update (oobCount, r, Array.sub (oobCount, r) + 1);
                          addP 0;
                          updOob (r + 1)
                        end
                  in
                    updOob 0
                  end
              | _ => ()
          in
            buildAll (tIdx + 1, g2, finalTree :: accRev)
          end

      val trees = buildAll (0, Random.fromSeed (#seed treeCfgBase), [])
      val oobOpt =
        if not trackOob then NONE
        else
          let
            fun evalOob (r, nValid, nCorrect) =
              if r >= n then
                if nValid = 0 then NONE
                else SOME (Real.fromInt nCorrect / Real.fromInt nValid)
              else if Array.sub (oobCount, r) = 0 then
                evalOob (r + 1, nValid, nCorrect)
              else
                let
                  val oBase = r * nClasses
                  fun bestC (c, bc, bv) =
                    if c >= nClasses then bc
                    else
                      let val v = RealArray.sub (oobProbaSum, oBase + c)
                      in if v > bv then bestC (c + 1, c, v) else bestC (c + 1, bc, bv) end
                  val predC = bestC (1, 0, RealArray.sub (oobProbaSum, oBase))
                  val ok = if predC = Vector.sub (yIdx, r) then 1 else 0
                in
                  evalOob (r + 1, nValid + 1, nCorrect + ok)
                end
          in
            evalOob (0, 0, 0)
          end
    in
      (classes, p, trees, oobOpt)
    end

  fun predictForestProba (trees : cart_tree vector, nFeatures : int, nClasses : int, x : Tensor.f64)
      : int * RealVector.vector =
    let
      val (m, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        if p <> nFeatures then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString nFeatures ^ " features, got " ^ Int.toString p)
        else ()
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val nTrees = Vector.length trees
      val acc = RealArray.array (m * nClasses, 0.0)
      val invK = 1.0 / Real.fromInt nClasses
      val invT = 1.0 / Real.fromInt nTrees
      fun addTree tIdx =
        if tIdx >= nTrees then ()
        else
          let
            val t = Vector.sub (trees, tIdx)
            val valRv = Tensor.toRealVector (Tensor.contiguous (#value t))
            fun lpRow r =
              if r >= m then ()
              else
                let
                  val leaf = traverseLeaf (t, xv, r * p)
                  val vBase = leaf * nClasses
                  val oBase = r * nClasses
                  fun sumC (c, s) =
                    if c >= nClasses then s
                    else sumC (c + 1, s + Real.max (0.0, RealVector.sub (valRv, vBase + c)))
                  val s = sumC (0, 0.0)
                  fun addC c =
                    if c >= nClasses then ()
                    else
                      let
                        val prob =
                          if s <= 0.0 then invK
                          else Real.max (0.0, RealVector.sub (valRv, vBase + c)) / s
                      in
                        RealArray.update (acc, oBase + c, RealArray.sub (acc, oBase + c) + prob);
                        addC (c + 1)
                      end
                in
                  addC 0;
                  lpRow (r + 1)
                end
          in
            lpRow 0;
            addTree (tIdx + 1)
          end
      val () = addTree 0
      val out = RealVector.tabulate (m * nClasses, fn i => RealArray.sub (acc, i) * invT)
    in
      (m, out)
    end

  fun fitForestRegressor (criterion : reg_criterion, cfg : forest_config, extraTrees : bool)
                         (x : Tensor.f64, y : Tensor.f64, wOpt : Tensor.f64 option)
      : int * cart_tree vector * real option =
    let
      val nEst = validateForestConfig cfg
      val (n, p, cols, yv, baseWeights, allSamples) = prepareRegInputs (criterion, x, y, wOpt)
      val bootBaseW = Option.map (fn _ => baseWeights) wOpt
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val treeCfgBase = #tree cfg
      val trackOob = #oobScore cfg andalso #bootstrap cfg
      val oobSum = if trackOob then RealArray.array (n, 0.0) else RealArray.array (0, 0.0)
      val oobCount = if trackOob then Array.array (n, 0) else Array.array (0, 0)

      fun buildAll (tIdx, g, accRev) =
        if tIdx >= nEst then Vector.fromList (List.rev accRev)
        else
          let
            val (tSeedW, g1) = Random.word64 g
            val (bootSeedW, g2) = Random.word64 g1
            val tCfg = treeWithSeed (treeCfgBase, tSeedW)
            val (samples, wVec, isInBagOpt) =
              if #bootstrap cfg then
                let val (sb, wv, inB, _) = makeBootstrapSample (n, #maxSamples cfg, bootBaseW, Random.fromSeed bootSeedW)
                in (sb, wv, SOME inB) end
              else
                (Array.tabulate (n, fn i => Array.sub (allSamples, i)), baseWeights, NONE)
            val rawTree = buildRegTree (criterion, tCfg, extraTrees, cols, yv, wVec, samples, NONE)
            val finalTree =
              if #ccpAlpha tCfg > 0.0 then
                #pruned (computeCcpPathAndPrune (rawTree, 1, SOME (#ccpAlpha tCfg)))
              else
                rawTree
            val () =
              case (trackOob, isInBagOpt) of
                (true, SOME inBag) =>
                  let
                    val valRv = Tensor.toRealVector (Tensor.contiguous (#value finalTree))
                    fun updOob r =
                      if r >= n then ()
                      else if Array.sub (inBag, r) then updOob (r + 1)
                      else
                        let val leaf = traverseLeaf (finalTree, xv, r * p)
                        in
                          Array.update (oobCount, r, Array.sub (oobCount, r) + 1);
                          RealArray.update (oobSum, r,
                            RealArray.sub (oobSum, r) + RealVector.sub (valRv, leaf));
                          updOob (r + 1)
                        end
                  in
                    updOob 0
                  end
              | _ => ()
          in
            buildAll (tIdx + 1, g2, finalTree :: accRev)
          end

      val trees = buildAll (0, Random.fromSeed (#seed treeCfgBase), [])
      val oobOpt =
        if not trackOob then NONE
        else
          let
            fun collectSum (r, nValid, ySum) =
              if r >= n then (nValid, ySum)
              else if Array.sub (oobCount, r) = 0 then collectSum (r + 1, nValid, ySum)
              else collectSum (r + 1, nValid + 1, ySum + RealVector.sub (yv, r))
            val (nValid, ySum) = collectSum (0, 0, 0.0)
          in
            if nValid = 0 then NONE
            else
              let
                val yMean = ySum / Real.fromInt nValid
                fun r2Acc (r, ssRes, ssTot) =
                  if r >= n then (ssRes, ssTot)
                  else if Array.sub (oobCount, r) = 0 then r2Acc (r + 1, ssRes, ssTot)
                  else
                    let
                      val yi = RealVector.sub (yv, r)
                      val pred = RealArray.sub (oobSum, r) / Real.fromInt (Array.sub (oobCount, r))
                      val dRes = yi - pred
                      val dTot = yi - yMean
                    in
                      r2Acc (r + 1, ssRes + dRes * dRes, ssTot + dTot * dTot)
                    end
                val (ssRes, ssTot) = r2Acc (0, 0.0, 0.0)
                val r2 =
                  if ssTot <= 0.0 then (if ssRes <= 0.0 then 1.0 else 0.0)
                  else 1.0 - ssRes / ssTot
              in
                SOME r2
              end
          end
    in
      (p, trees, oobOpt)
    end

  fun predictForestReg (trees : cart_tree vector, nFeatures : int, x : Tensor.f64) : Tensor.f64 =
    let
      val (m, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        if p <> nFeatures then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString nFeatures ^ " features, got " ^ Int.toString p)
        else ()
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val nTrees = Vector.length trees
      val acc = RealArray.array (m, 0.0)
      val invT = 1.0 / Real.fromInt nTrees
      fun addTree tIdx =
        if tIdx >= nTrees then ()
        else
          let
            val t = Vector.sub (trees, tIdx)
            val valRv = Tensor.toRealVector (Tensor.contiguous (#value t))
            fun lpRow r =
              if r >= m then ()
              else
                let val leaf = traverseLeaf (t, xv, r * p)
                in
                  RealArray.update (acc, r, RealArray.sub (acc, r) + RealVector.sub (valRv, leaf));
                  lpRow (r + 1)
                end
          in
            lpRow 0;
            addTree (tIdx + 1)
          end
      val () = addTree 0
    in
      Tensor.fromRealVector ([m], RealVector.tabulate (m, fn i => RealArray.sub (acc, i) * invT))
    end

  fun validateForestTrees (nFeatures : int, expectedOut : int option, trees : cart_tree vector) : unit =
    let
      val lim = MlError.defaultLimits
      val nTrees = Vector.length trees
      val () =
        if nTrees < 1 then
          MlError.fail (MlError.EmptyData, "forest trees vector must be non-empty")
        else if nTrees > #maxTrees lim then
          MlError.fail (MlError.LimitExceeded, "forest tree count exceeds maxTrees")
        else ()
      fun chk i =
        if i >= nTrees then ()
        else (ignore (validateCartTree (nFeatures, expectedOut, Vector.sub (trees, i))); chk (i + 1))
    in
      chk 0
    end

  fun fitRfClassifier {criterion, config} (x, y) : rf_classifier =
    let val (classes, p, trees, oob) = fitForestClassifier (criterion, config, false) (x, y, NONE)
    in {classes = classes, nFeatures = p, trees = trees, oobScore = oob} end

  fun predictProbaRf (model : rf_classifier) (x : Tensor.f64) : Tensor.f64 =
    let
      val k = Tensor.size (#classes model)
      val (m, probaRv) = predictForestProba (#trees model, #nFeatures model, k, x)
    in
      Tensor.fromRealVector ([m, k], probaRv)
    end

  fun predictRfClassifier (model : rf_classifier) (x : Tensor.f64) : Tensor.i64 =
    let
      val k = Tensor.size (#classes model)
      val (m, probaRv) = predictForestProba (#trees model, #nFeatures model, k, x)
    in
      argmaxClasses (#classes model, probaRv, m, k)
    end

  fun rfClassifierOobScore (model : rf_classifier) = #oobScore model
  fun rfClassifierImportances (model : rf_classifier) = forestImportances (#trees model, #nFeatures model)
  fun rfClassifierTrees (model : rf_classifier) =
    {classes = #classes model, nFeatures = #nFeatures model, trees = #trees model}

  fun fromRfClassifierSpec {classes, nFeatures, trees, oobScore} : rf_classifier =
    let
      val k = validateClassesTensor classes
      val () = validateForestTrees (nFeatures, SOME k, trees)
      val () =
        case oobScore of
          NONE => ()
        | SOME s =>
            if not (Real.isFinite s) then
              MlError.fail (MlError.NonFiniteInput, "oobScore must be finite")
            else ()
    in
      {classes = Tensor.contiguous classes, nFeatures = nFeatures, trees = trees, oobScore = oobScore}
    end

  fun fitRfRegressor {criterion, config} (x, y) : rf_regressor =
    let val (p, trees, oob) = fitForestRegressor (criterion, config, false) (x, y, NONE)
    in {nFeatures = p, trees = trees, oobScore = oob} end

  fun predictRfRegressor (model : rf_regressor) (x : Tensor.f64) : Tensor.f64 =
    predictForestReg (#trees model, #nFeatures model, x)

  fun rfRegressorOobScore (model : rf_regressor) = #oobScore model
  fun rfRegressorImportances (model : rf_regressor) = forestImportances (#trees model, #nFeatures model)
  fun rfRegressorTrees (model : rf_regressor) = {nFeatures = #nFeatures model, trees = #trees model}

  fun fromRfRegressorSpec {nFeatures, trees, oobScore} : rf_regressor =
    let
      val () = validateForestTrees (nFeatures, SOME 1, trees)
      val () =
        case oobScore of
          NONE => ()
        | SOME s =>
            if not (Real.isFinite s) then
              MlError.fail (MlError.NonFiniteInput, "oobScore must be finite")
            else ()
    in
      {nFeatures = nFeatures, trees = trees, oobScore = oobScore}
    end

  fun fitEtClassifier {criterion, config} (x, y) : et_classifier =
    let val (classes, p, trees, _) = fitForestClassifier (criterion, config, true) (x, y, NONE)
    in {classes = classes, nFeatures = p, trees = trees} end

  fun predictProbaEt (model : et_classifier) (x : Tensor.f64) : Tensor.f64 =
    let
      val k = Tensor.size (#classes model)
      val (m, probaRv) = predictForestProba (#trees model, #nFeatures model, k, x)
    in
      Tensor.fromRealVector ([m, k], probaRv)
    end

  fun predictEtClassifier (model : et_classifier) (x : Tensor.f64) : Tensor.i64 =
    let
      val k = Tensor.size (#classes model)
      val (m, probaRv) = predictForestProba (#trees model, #nFeatures model, k, x)
    in
      argmaxClasses (#classes model, probaRv, m, k)
    end

  fun etClassifierImportances (model : et_classifier) = forestImportances (#trees model, #nFeatures model)
  fun etClassifierTrees (model : et_classifier) =
    {classes = #classes model, nFeatures = #nFeatures model, trees = #trees model}

  fun fromEtClassifierSpec {classes, nFeatures, trees} : et_classifier =
    let
      val k = validateClassesTensor classes
      val () = validateForestTrees (nFeatures, SOME k, trees)
    in
      {classes = Tensor.contiguous classes, nFeatures = nFeatures, trees = trees}
    end

  fun fitEtRegressor {criterion, config} (x, y) : et_regressor =
    let val (p, trees, _) = fitForestRegressor (criterion, config, true) (x, y, NONE)
    in {nFeatures = p, trees = trees} end

  fun predictEtRegressor (model : et_regressor) (x : Tensor.f64) : Tensor.f64 =
    predictForestReg (#trees model, #nFeatures model, x)

  fun etRegressorImportances (model : et_regressor) = forestImportances (#trees model, #nFeatures model)
  fun etRegressorTrees (model : et_regressor) = {nFeatures = #nFeatures model, trees = #trees model}

  fun fromEtRegressorSpec {nFeatures, trees} : et_regressor =
    let val () = validateForestTrees (nFeatures, SOME 1, trees)
    in {nFeatures = nFeatures, trees = trees} end

  (* ---- AdaBoost Classifier (SAMME) & Regressor (AdaBoost.R2) ---- *)

  fun fitAdaBoostClassifierWeighted (cfg : adaboost_config)
                                    (x : Tensor.f64, y : Tensor.i64, wOpt : Tensor.f64 option)
      : adaboost_classifier =
    let
      val () = validateAdaConfig (#nEstimators cfg, #learningRate cfg, #maxDepth cfg)
      val (n, p, classes, nClasses, cols, yIdx, initW, allSamples) =
        prepareClassInputs (x, y, wOpt)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val nEst = #nEstimators cfg
      val lr = #learningRate cfg
      val maxD = #maxDepth cfg
      val baseCfg = {
        maxDepth = SOME maxD,
        minSamplesSplit = 2,
        minSamplesLeaf = 1,
        minWeightFractionLeaf = 0.0,
        maxFeatures = AllFeatures,
        minImpurityDecrease = 0.0,
        ccpAlpha = 0.0,
        seed = #seed cfg
      }
      val wArr =
        case wOpt of
          NONE => RealArray.array (n, 1.0 / Real.fromInt n)
        | SOME _ => RealArray.tabulate (n, fn i => RealVector.sub (initW, i))

      fun normWeights () =
        let
          fun sumW (i, s) = if i >= n then s else sumW (i + 1, s + RealArray.sub (wArr, i))
          val s = sumW (0, 0.0)
          val () =
            if s <= 0.0 then
              let val u = 1.0 / Real.fromInt n
                  fun rst i = if i >= n then () else (RealArray.update (wArr, i, u); rst (i + 1))
              in rst 0 end
            else
              let fun dv i = if i >= n then () else (RealArray.update (wArr, i, RealArray.sub (wArr, i) / s); dv (i + 1))
              in dv 0 end
        in () end

      fun boost (m, g, treesRev, alphasRev) =
        if m >= nEst then (treesRev, alphasRev)
        else
          let
            val () = normWeights ()
            val (tSeed, g') = Random.word64 g
            val wVec = RealArray.vector wArr
            val tCfg = treeWithSeed (baseCfg, tSeed)
            val tree = buildClassTree (Gini, tCfg, false, cols, yIdx, wVec, allSamples, nClasses, SOME 1.0)
          in
            if nClasses = 1 then
              (tree :: treesRev, 1.0 :: alphasRev)
            else
              let
                val valRv = Tensor.toRealVector (Tensor.contiguous (#value tree))
                val isErr = Array.array (n, false)
                fun evalSample (i, errW) =
                  if i >= n then errW
                  else
                    let
                      val leaf = traverseLeaf (tree, xv, i * p)
                      val vBase = leaf * nClasses
                      fun bestC (c, bc, bv) =
                        if c >= nClasses then bc
                        else
                          let val v = RealVector.sub (valRv, vBase + c)
                          in if v > bv then bestC (c + 1, c, v) else bestC (c + 1, bc, bv) end
                      val predC = bestC (1, 0, RealVector.sub (valRv, vBase))
                      val wrong = predC <> Vector.sub (yIdx, i)
                    in
                      Array.update (isErr, i, wrong);
                      if wrong then evalSample (i + 1, errW + RealVector.sub (wVec, i))
                      else evalSample (i + 1, errW)
                    end
                val err = evalSample (0, 0.0)
              in
                if err <= 0.0 then
                  (tree :: treesRev, 1.0 :: alphasRev)
                else if err >= 1.0 - 1.0 / Real.fromInt nClasses then
                  if m = 0 then (tree :: treesRev, 1.0 :: alphasRev)
                  else (treesRev, alphasRev)
                else
                  let
                    val errSafe = Real.max (1.0e~15, err)
                    val alpha = lr * (Math.ln ((1.0 - errSafe) / errSafe) + Math.ln (Real.fromInt (nClasses - 1)))
                  in
                    if alpha <= 0.0 then
                      if m = 0 then (tree :: treesRev, 1.0 :: alphasRev)
                      else (treesRev, alphasRev)
                    else
                      let
                        val expCap = Real.min (50.0, alpha)
                        val mult = Math.exp expCap
                        fun updW i =
                          if i >= n then ()
                          else
                            (if Array.sub (isErr, i) then
                               RealArray.update (wArr, i, RealArray.sub (wArr, i) * mult)
                             else ();
                             updW (i + 1))
                      in
                        updW 0;
                        boost (m + 1, g', tree :: treesRev, alpha :: alphasRev)
                      end
                  end
              end
          end

      val (treesRev, alphasRev) = boost (0, Random.fromSeed (#seed cfg), [], [])
    in
      {
        classes = classes,
        nFeatures = p,
        trees = Vector.fromList (List.rev treesRev),
        estimatorWeights = RealVector.fromList (List.rev alphasRev)
      }
    end

  fun fitAdaBoostClassifier (cfg : adaboost_config) (x : Tensor.f64, y : Tensor.i64)
      : adaboost_classifier =
    fitAdaBoostClassifierWeighted cfg (x, y, NONE)

  fun evalAdaBoostScores (model : adaboost_classifier, x : Tensor.f64) : int * int * RealArray.array =
    let
      val (m, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val nFeat = #nFeatures model
      val () =
        if p <> nFeat then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString nFeat ^ " features, got " ^ Int.toString p)
        else ()
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val nClasses = Tensor.size (#classes model)
      val trees = #trees model
      val ws = #estimatorWeights model
      val nTrees = Vector.length trees
      val scores = RealArray.array (m * nClasses, 0.0)
      fun addTree tIdx =
        if tIdx >= nTrees then ()
        else
          let
            val t = Vector.sub (trees, tIdx)
            val w = RealVector.sub (ws, tIdx)
            val valRv = Tensor.toRealVector (Tensor.contiguous (#value t))
            fun lpRow r =
              if r >= m then ()
              else
                let
                  val leaf = traverseLeaf (t, xv, r * p)
                  val vBase = leaf * nClasses
                  fun bestC (c, bc, bv) =
                    if c >= nClasses then bc
                    else
                      let val v = RealVector.sub (valRv, vBase + c)
                      in if v > bv then bestC (c + 1, c, v) else bestC (c + 1, bc, bv) end
                  val predC = bestC (1, 0, RealVector.sub (valRv, vBase))
                  val idx = r * nClasses + predC
                in
                  RealArray.update (scores, idx, RealArray.sub (scores, idx) + w);
                  lpRow (r + 1)
                end
          in
            lpRow 0;
            addTree (tIdx + 1)
          end
      val () = addTree 0
    in
      (m, nClasses, scores)
    end

  fun predictAdaBoostClassifier (model : adaboost_classifier) (x : Tensor.f64) : Tensor.i64 =
    let
      val (m, nClasses, scores) = evalAdaBoostScores (model, x)
      val cv = Tensor.toVector (#classes model)
      val out = Vector.tabulate (m, fn r =>
        let
          val base = r * nClasses
          fun best (c, bc, bv) =
            if c >= nClasses then Vector.sub (cv, bc)
            else
              let val v = RealArray.sub (scores, base + c)
              in if v > bv then best (c + 1, c, v) else best (c + 1, bc, bv) end
        in
          best (1, 0, RealArray.sub (scores, base))
        end)
    in
      Tensor.fromVector TensorDtype.i64 ([m], out)
    end

  fun predictProbaAdaBoost (model : adaboost_classifier) (x : Tensor.f64) : Tensor.f64 =
    let
      val (m, nClasses, scores) = evalAdaBoostScores (model, x)
      val ws = #estimatorWeights model
      val nT = RealVector.length ws
      fun sumW (i, s) = if i >= nT then s else sumW (i + 1, s + RealVector.sub (ws, i))
      val wTot = Real.max (1.0e~12, sumW (0, 0.0))
      val scale = 1.0 / (Real.fromInt (Int.max (1, nClasses - 1)) * wTot)
      val out = RealArray.array (m * nClasses, 0.0)
      fun softmaxRow r =
        if r >= m then ()
        else
          let
            val base = r * nClasses
            fun maxS (c, mx) =
              if c >= nClasses then mx
              else maxS (c + 1, Real.max (mx, RealArray.sub (scores, base + c) * scale))
            val mx = maxS (1, RealArray.sub (scores, base) * scale)
            fun expSum (c, s) =
              if c >= nClasses then s
              else
                let val e = Math.exp (RealArray.sub (scores, base + c) * scale - mx)
                in RealArray.update (out, base + c, e); expSum (c + 1, s + e) end
            val s = expSum (0, 0.0)
            fun norm c =
              if c >= nClasses then ()
              else (RealArray.update (out, base + c, RealArray.sub (out, base + c) / s); norm (c + 1))
          in
            norm 0;
            softmaxRow (r + 1)
          end
      val () = softmaxRow 0
    in
      Tensor.fromRealVector ([m, nClasses], RealArray.vector out)
    end

  fun adaBoostClassifierInfo (model : adaboost_classifier) = {
    classes = #classes model,
    nFeatures = #nFeatures model,
    trees = #trees model,
    estimatorWeights = #estimatorWeights model
  }

  fun fromAdaBoostClassifierSpec {classes, nFeatures, trees, estimatorWeights} : adaboost_classifier =
    let
      val k = validateClassesTensor classes
      val () = validateForestTrees (nFeatures, SOME k, trees)
      val nT = Vector.length trees
      val () =
        if RealVector.length estimatorWeights <> nT then
          MlError.fail (MlError.ShapeMismatch,
            "estimatorWeights length does not match trees length")
        else
          let
            fun chk i =
              if i >= nT then ()
              else
                let val w = RealVector.sub (estimatorWeights, i)
                in
                  if not (Real.isFinite w) then
                    MlError.fail (MlError.NonFiniteInput, "estimatorWeights contains non-finite value")
                  else if w < 0.0 then
                    MlError.fail (MlError.InvalidInput, "estimatorWeights must be non-negative")
                  else chk (i + 1)
                end
          in
            chk 0
          end
    in
      {
        classes = Tensor.contiguous classes,
        nFeatures = nFeatures,
        trees = trees,
        estimatorWeights = estimatorWeights
      }
    end

  fun fitAdaBoostRegressorWeighted {nEstimators, learningRate, maxDepth, loss, seed}
                                   (x : Tensor.f64, y : Tensor.f64, wOpt : Tensor.f64 option)
      : adaboost_regressor =
    let
      val () = validateAdaConfig (nEstimators, learningRate, maxDepth)
      val () =
        if loss <> "linear" andalso loss <> "square" andalso loss <> "exponential" then
          MlError.fail (MlError.InvalidConfig,
            "AdaBoostRegressor loss must be \"linear\", \"square\", or \"exponential\"")
        else ()
      val (n, p, cols, yv, initW, allSamples) = prepareRegInputs (SquaredError, x, y, wOpt)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val baseCfg = {
        maxDepth = SOME maxDepth,
        minSamplesSplit = 2,
        minSamplesLeaf = 1,
        minWeightFractionLeaf = 0.0,
        maxFeatures = AllFeatures,
        minImpurityDecrease = 0.0,
        ccpAlpha = 0.0,
        seed = seed
      }
      val wArr =
        case wOpt of
          NONE => RealArray.array (n, 1.0 / Real.fromInt n)
        | SOME _ => RealArray.tabulate (n, fn i => RealVector.sub (initW, i))
      val errArr = RealArray.array (n, 0.0)

      fun normWeights () =
        let
          fun sumW (i, s) = if i >= n then s else sumW (i + 1, s + RealArray.sub (wArr, i))
          val s = sumW (0, 0.0)
          val () =
            if s <= 0.0 then
              let val u = 1.0 / Real.fromInt n
                  fun rst i = if i >= n then () else (RealArray.update (wArr, i, u); rst (i + 1))
              in rst 0 end
            else
              let fun dv i = if i >= n then () else (RealArray.update (wArr, i, RealArray.sub (wArr, i) / s); dv (i + 1))
              in dv 0 end
        in () end

      fun boost (m, g, treesRev, alphasRev) =
        if m >= nEstimators then (treesRev, alphasRev)
        else
          let
            val () = normWeights ()
            val (tSeed, g') = Random.word64 g
            val wVec = RealArray.vector wArr
            val tCfg = treeWithSeed (baseCfg, tSeed)
            val tree = buildRegTree (SquaredError, tCfg, false, cols, yv, wVec, allSamples, SOME 1.0)
            val valRv = Tensor.toRealVector (Tensor.contiguous (#value tree))
            fun evalErr (i, maxE) =
              if i >= n then maxE
              else
                let
                  val leaf = traverseLeaf (tree, xv, i * p)
                  val pred = RealVector.sub (valRv, leaf)
                  val e = Real.abs (RealVector.sub (yv, i) - pred)
                in
                  RealArray.update (errArr, i, e);
                  evalErr (i + 1, Real.max (maxE, e))
                end
            val dMax = evalErr (0, 0.0)
          in
            if dMax <= 0.0 then
              (tree :: treesRev, 1.0 :: alphasRev)
            else
              let
                fun lossVal e =
                  let val r = e / dMax
                  in
                    if loss = "linear" then r
                    else if loss = "square" then r * r
                    else 1.0 - Math.exp (~r)
                  end
                fun avgLoss (i, acc) =
                  if i >= n then acc
                  else
                    let val l = lossVal (RealArray.sub (errArr, i))
                    in RealArray.update (errArr, i, l); avgLoss (i + 1, acc + RealVector.sub (wVec, i) * l) end
                val lBar = avgLoss (0, 0.0)
              in
                if lBar >= 0.5 then
                  if m = 0 then (tree :: treesRev, 1.0 :: alphasRev)
                  else (treesRev, alphasRev)
                else if lBar <= 0.0 then
                  (tree :: treesRev, 1.0 :: alphasRev)
                else
                  let
                    val beta = Real.max (1.0e~15, lBar / (1.0 - lBar))
                    val lnBeta = Math.ln beta
                    val alpha = learningRate * (~lnBeta)
                    fun updW i =
                      if i >= n then ()
                      else
                        let
                          val li = RealArray.sub (errArr, i)
                          val powExp = learningRate * (1.0 - li)
                          val mult = Math.exp (Real.max (~50.0, powExp * lnBeta))
                        in
                          RealArray.update (wArr, i, RealArray.sub (wArr, i) * mult);
                          updW (i + 1)
                        end
                  in
                    updW 0;
                    boost (m + 1, g', tree :: treesRev, alpha :: alphasRev)
                  end
              end
          end

      val (treesRev, alphasRev) = boost (0, Random.fromSeed seed, [], [])
    in
      {
        nFeatures = p,
        trees = Vector.fromList (List.rev treesRev),
        estimatorWeights = RealVector.fromList (List.rev alphasRev)
      }
    end

  fun fitAdaBoostRegressor spec (x : Tensor.f64, y : Tensor.f64) : adaboost_regressor =
    fitAdaBoostRegressorWeighted spec (x, y, NONE)

  fun predictAdaBoostRegressor (model : adaboost_regressor) (x : Tensor.f64) : Tensor.f64 =
    let
      val (m, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val nFeat = #nFeatures model
      val () =
        if p <> nFeat then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString nFeat ^ " features, got " ^ Int.toString p)
        else ()
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val trees = #trees model
      val ws = #estimatorWeights model
      val nT = Vector.length trees
      val treeVals = Vector.tabulate (nT, fn t =>
        Tensor.toRealVector (Tensor.contiguous (#value (Vector.sub (trees, t)))))
      val preds = RealArray.array (nT, 0.0)
      val idxArr = Array.tabulate (nT, fn i => i)
      val wSum =
        let
          fun lp (i, s) = if i >= nT then s else lp (i + 1, s + RealVector.sub (ws, i))
        in
          lp (0, 0.0)
        end
      val halfW = if wSum > 0.0 then 0.5 * wSum else 0.5 * Real.fromInt nT
      val out = RealArray.array (m, 0.0)
      fun predRow r =
        if r >= m then ()
        else
          let
            fun collect t =
              if t >= nT then ()
              else
                let
                  val tr = Vector.sub (trees, t)
                  val valRv = Vector.sub (treeVals, t)
                  val leaf = traverseLeaf (tr, xv, r * p)
                in
                  RealArray.update (preds, t, RealVector.sub (valRv, leaf));
                  Array.update (idxArr, t, t);
                  collect (t + 1)
                end
            val () = collect 0
            val () = sortIntArray (fn (a, b) =>
              Real.compare (RealArray.sub (preds, a), RealArray.sub (preds, b))) idxArr
            fun findMed (i, acc) =
              if i >= nT - 1 then RealArray.sub (preds, Array.sub (idxArr, nT - 1))
              else
                let
                  val tIdx = Array.sub (idxArr, i)
                  val w = if wSum > 0.0 then RealVector.sub (ws, tIdx) else 1.0
                  val acc' = acc + w
                in
                  if acc' >= halfW then RealArray.sub (preds, tIdx)
                  else findMed (i + 1, acc')
                end
          in
            RealArray.update (out, r, findMed (0, 0.0));
            predRow (r + 1)
          end
      val () = predRow 0
    in
      Tensor.fromRealVector ([m], RealArray.vector out)
    end

  fun adaBoostRegressorInfo (model : adaboost_regressor) = {
    nFeatures = #nFeatures model,
    trees = #trees model,
    estimatorWeights = #estimatorWeights model
  }

  fun fromAdaBoostRegressorSpec {nFeatures, trees, estimatorWeights} : adaboost_regressor =
    let
      val () = validateForestTrees (nFeatures, SOME 1, trees)
      val nT = Vector.length trees
      val () =
        if RealVector.length estimatorWeights <> nT then
          MlError.fail (MlError.ShapeMismatch,
            "estimatorWeights length does not match trees length")
        else
          let
            fun chk i =
              if i >= nT then ()
              else
                let val w = RealVector.sub (estimatorWeights, i)
                in
                  if not (Real.isFinite w) then
                    MlError.fail (MlError.NonFiniteInput, "estimatorWeights contains non-finite value")
                  else if w < 0.0 then
                    MlError.fail (MlError.InvalidInput, "estimatorWeights must be non-negative")
                  else chk (i + 1)
                end
          in
            chk 0
          end
    in
      {nFeatures = nFeatures, trees = trees, estimatorWeights = estimatorWeights}
    end

  (* ---- MlPipe Adapters ---- *)

  fun asDtClassifier spec : MlPipe.classifier_spec = {
    name = "DecisionTreeClassifier",
    fit = fn (x, y, wOpt) =>
      let val m = fitDtClassifier spec {x = x, y = y, sampleWeight = wOpt}
      in {
        name = "DecisionTreeClassifier",
        classes = #classes m,
        predict = predictDtClassifier m,
        predictProba = SOME (predictProbaDt m),
        decisionFunction = NONE
      } end
  }

  fun asDtRegressor spec : MlPipe.regressor_spec = {
    name = "DecisionTreeRegressor",
    fit = fn (x, y, wOpt) =>
      let val m = fitDtRegressor spec {x = x, y = y, sampleWeight = wOpt}
      in {
        name = "DecisionTreeRegressor",
        predict = predictDtRegressor m
      } end
  }

  fun asRfClassifier {criterion, config} : MlPipe.classifier_spec = {
    name = "RandomForestClassifier",
    fit = fn (x, y, wOpt) =>
      let
        val (classes, p, trees, oob) = fitForestClassifier (criterion, config, false) (x, y, wOpt)
        val m : rf_classifier = {classes = classes, nFeatures = p, trees = trees, oobScore = oob}
      in {
        name = "RandomForestClassifier",
        classes = #classes m,
        predict = predictRfClassifier m,
        predictProba = SOME (predictProbaRf m),
        decisionFunction = NONE
      } end
  }

  fun asRfRegressor {criterion, config} : MlPipe.regressor_spec = {
    name = "RandomForestRegressor",
    fit = fn (x, y, wOpt) =>
      let
        val (p, trees, oob) = fitForestRegressor (criterion, config, false) (x, y, wOpt)
        val m : rf_regressor = {nFeatures = p, trees = trees, oobScore = oob}
      in {
        name = "RandomForestRegressor",
        predict = predictRfRegressor m
      } end
  }

  fun asEtClassifier {criterion, config} : MlPipe.classifier_spec = {
    name = "ExtraTreesClassifier",
    fit = fn (x, y, wOpt) =>
      let
        val (classes, p, trees, _) = fitForestClassifier (criterion, config, true) (x, y, wOpt)
        val m : et_classifier = {classes = classes, nFeatures = p, trees = trees}
      in {
        name = "ExtraTreesClassifier",
        classes = #classes m,
        predict = predictEtClassifier m,
        predictProba = SOME (predictProbaEt m),
        decisionFunction = NONE
      } end
  }

  fun asEtRegressor {criterion, config} : MlPipe.regressor_spec = {
    name = "ExtraTreesRegressor",
    fit = fn (x, y, wOpt) =>
      let
        val (p, trees, _) = fitForestRegressor (criterion, config, true) (x, y, wOpt)
        val m : et_regressor = {nFeatures = p, trees = trees}
      in {
        name = "ExtraTreesRegressor",
        predict = predictEtRegressor m
      } end
  }

  fun asAdaBoostClassifier cfg : MlPipe.classifier_spec = {
    name = "AdaBoostClassifier",
    fit = fn (x, y, wOpt) =>
      let
        val m = fitAdaBoostClassifierWeighted cfg (x, y, wOpt)
      in {
        name = "AdaBoostClassifier",
        classes = #classes m,
        predict = predictAdaBoostClassifier m,
        predictProba = SOME (predictProbaAdaBoost m),
        decisionFunction = NONE
      } end
  }

  fun asAdaBoostRegressor spec : MlPipe.regressor_spec = {
    name = "AdaBoostRegressor",
    fit = fn (x, y, wOpt) =>
      let
        val m = fitAdaBoostRegressorWeighted spec (x, y, wOpt)
      in {
        name = "AdaBoostRegressor",
        predict = predictAdaBoostRegressor m
      } end
  }
end
