(* Community detection, spectral clustering, k-core/k-truss, triangles,
   structural cohesion, link prediction, and multilevel coarsening.

   Implements: GRAPH_COMMUNITY *)
structure GraphCommunity :> GRAPH_COMMUNITY =
struct
  type node_id = GraphCsr.node_id
  type edge_id = GraphCsr.edge_id

  type community_options = {
    resolution : real,
    maxLevels : int,
    maxIter : int,
    seed : Word64.word,
    weighted : bool
  }

  type leiden_options = {
    resolution : real,
    theta : real,
    maxLevels : int,
    maxIter : int,
    seed : Word64.word,
    weighted : bool
  }

  type partition_result = {
    communityOf : int vector,
    communities : node_id list vector,
    count : int,
    modularity : real,
    hierarchy : GraphHierarchy.t
  }

  datatype link_metric =
      CommonNeighbors
    | Jaccard
    | AdamicAdar
    | ResourceAllocation
    | PreferentialAttachment
    | SimRank of {decay : real, maxIter : int, tol : real}

  datatype coarsen_strategy =
      HeavyEdgeMatching
    | WalshawHu
    | AlgebraicDistance of {rounds : int, omega : real, seed : Word64.word}

  type coarsen_options = {
    strategy : coarsen_strategy,
    targetNodes : int,
    maxLevels : int,
    minRatio : real,
    weighted : bool
  }

  val defaultCommunity : community_options = {
    resolution = 1.0,
    maxLevels = 32,
    maxIter = 50,
    seed = 0w1,
    weighted = true
  }

  val defaultLeiden : leiden_options = {
    resolution = 1.0,
    theta = 0.01,
    maxLevels = 32,
    maxIter = 50,
    seed = 0w1,
    weighted = true
  }

  val defaultCoarsen : coarsen_options = {
    strategy = HeavyEdgeMatching,
    targetNodes = 50,
    maxLevels = 32,
    minRatio = 0.85,
    weighted = true
  }

  (* ---- Internal Helpers ---- *)

  fun checkNonNegWeight (w : real) : unit =
    if not (Real.isFinite w) orelse w < 0.0 then
      GraphError.fail (GraphError.InvalidArgument, "edge weight must be finite and non-negative")
    else ()

  fun activeInfo (vw : GraphCsr.view) : bool array * int array * int array * int =
    let
      val n = GraphCsr.viewNodeCount vw
      val active = Array.array (n, false)
      val origToDense = Array.array (n, ~1)
      val listRev = ref ([] : int list)
      val cnt = ref 0
      fun scan u =
        if u >= n then ()
        else
          (if GraphCsr.viewHasNode (vw, u) then
             (Array.update (active, u, true);
              Array.update (origToDense, u, !cnt);
              cnt := !cnt + 1;
              listRev := u :: !listRev)
           else ();
           scan (u + 1))
      val () = scan 0
      val denseToOrig = Array.fromList (List.rev (!listRev))
    in
      (active, origToDense, denseToOrig, !cnt)
    end

  fun shuffleArray (arr : int array, len : int, rng : Random.gen) : Random.gen =
    let
      fun loop (i, g) =
        if i <= 1 then g
        else
          let
            val (j, g') = Random.int (0, i - 1) g
            val tmp = Array.sub (arr, i - 1)
          in
            Array.update (arr, i - 1, Array.sub (arr, j));
            Array.update (arr, j, tmp);
            loop (i - 1, g')
          end
    in
      loop (len, rng)
    end

  (* Build deduplicated simple undirected adjacency over original node ids *)
  fun buildSimpleUndir (vw : GraphCsr.view)
      : bool array * int array * int * int vector vector * int vector * (int * int) vector =
    let
      val n = GraphCsr.viewNodeCount vw
      val (active, _, denseToOrig, nAct) = activeInfo vw
      val uvw = GraphCsr.undirectedView vw
      val seen = Array.array (n, ~1)
      val adjArr = Array.array (n, Vector.fromList [])
      val degArr = Array.array (n, 0)
      val edgesRev = ref ([] : (int * int) list)
      fun build i =
        if i >= nAct then ()
        else
          let
            val u = Array.sub (denseToOrig, i)
            val nbrs = ref ([] : int list)
            val d = ref 0
          in
            GraphCsr.viewFoldOut (fn (v, _, ()) =>
              if v <> u andalso Array.sub (active, v) andalso Array.sub (seen, v) <> u then
                (Array.update (seen, v, u);
                 nbrs := v :: !nbrs;
                 d := !d + 1;
                 if u < v then edgesRev := (u, v) :: !edgesRev else ())
              else ()) () (uvw, u);
            Array.update (adjArr, u, Vector.fromList (List.rev (!nbrs)));
            Array.update (degArr, u, !d);
            build (i + 1)
          end
      val () = build 0
    in
      (active, denseToOrig, nAct, Array.vector adjArr, Array.vector degArr,
       Vector.fromList (List.rev (!edgesRev)))
    end

  (* Compact weighted undirected graph without self-loops in adj list *)
  type cgraph = {
    n : int,
    ptr : int vector,
    nbr : int vector,
    wgt : real vector,
    deg : real vector,
    self2w : real vector,
    total2m : real
  }

  fun buildCGraphFromView (vw : GraphCsr.view, weighted : bool)
      : cgraph * int array * int array * int =
    let
      val nOrig = GraphCsr.viewNodeCount vw
      val mOrig = GraphCsr.viewEdgeCount vw
      val (active, origToDense, denseToOrig, nAct) = activeInfo vw
      val pairEntries = ref ([] : (int * int * real) list)
      val selfArr = Array.array (nAct, 0.0)
      val degArr = Array.array (nAct, 0.0)
      val total2m = ref 0.0
      fun scan e =
        if e >= mOrig then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let
               val (u0, v0) = GraphCsr.viewEdgeEndpoints (vw, e)
               val du = Array.sub (origToDense, u0)
               val dv = Array.sub (origToDense, v0)
             in
               if du >= 0 andalso dv >= 0 then
                 let val w = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
                 in
                   checkNonNegWeight w;
                   if w > 0.0 then
                     (total2m := !total2m + 2.0 * w;
                      if du = dv then
                        (Array.update (selfArr, du, Array.sub (selfArr, du) + 2.0 * w);
                         Array.update (degArr, du, Array.sub (degArr, du) + 2.0 * w))
                      else
                        let val (a, b) = if du < dv then (du, dv) else (dv, du)
                        in
                          pairEntries := (a, b, w) :: !pairEntries;
                          Array.update (degArr, du, Array.sub (degArr, du) + w);
                          Array.update (degArr, dv, Array.sub (degArr, dv) + w)
                        end)
                   else ()
                 end
               else ()
             end
           else ();
           scan (e + 1))
      val () = scan 0
      fun cmpPair ((a1, b1, _), (a2, b2, _)) =
        case Int.compare (a1, a2) of
          EQUAL => Int.compare (b1, b2)
        | ord => ord
      val sorted = ListSort.sort cmpPair (!pairEntries)
      fun merge ([], acc) = List.rev acc
        | merge ((a, b, w) :: tl, []) = merge (tl, [(a, b, w)])
        | merge ((a, b, w) :: tl, (a0, b0, w0) :: acc) =
            if a = a0 andalso b = b0 then merge (tl, (a0, b0, w0 + w) :: acc)
            else merge (tl, (a, b, w) :: (a0, b0, w0) :: acc)
      val merged = merge (sorted, [])
      val counts = Array.array (nAct, 0)
      val () = List.app (fn (a, b, _) =>
        (Array.update (counts, a, Array.sub (counts, a) + 1);
         Array.update (counts, b, Array.sub (counts, b) + 1))) merged
      val ptr = Array.array (nAct + 1, 0)
      fun pref (i, acc) =
        if i >= nAct then Array.update (ptr, nAct, acc)
        else let val c = Array.sub (counts, i) in Array.update (ptr, i, acc); pref (i + 1, acc + c) end
      val () = pref (0, 0)
      val totalAdj = Array.sub (ptr, nAct)
      val cur = Array.tabulate (nAct, fn i => Array.sub (ptr, i))
      val nbr = Array.array (totalAdj, 0)
      val wgt = Array.array (totalAdj, 0.0)
      val () = List.app (fn (a, b, w) =>
        let
          val pa = Array.sub (cur, a)
          val pb = Array.sub (cur, b)
        in
          Array.update (cur, a, pa + 1);
          Array.update (nbr, pa, b);
          Array.update (wgt, pa, w);
          Array.update (cur, b, pb + 1);
          Array.update (nbr, pb, a);
          Array.update (wgt, pb, w)
        end) merged
      val cg : cgraph = {
        n = nAct,
        ptr = Array.vector ptr,
        nbr = Array.vector nbr,
        wgt = Array.vector wgt,
        deg = Array.vector degArr,
        self2w = Array.vector selfArr,
        total2m = !total2m
      }
    in
      (cg, origToDense, denseToOrig, nOrig)
    end

  fun aggregateCGraph (cg : cgraph, fineToCoarse : int vector, coarseCount : int) : cgraph =
    let
      val n = #n cg
      val ptr = #ptr cg
      val nbr = #nbr cg
      val wgt = #wgt cg
      val self2w = #self2w cg
      val deg = #deg cg
      val selfArr = Array.array (coarseCount, 0.0)
      val degArr = Array.array (coarseCount, 0.0)
      val pairEntries = ref ([] : (int * int * real) list)
      fun scanU u =
        if u >= n then ()
        else
          let
            val cu = Vector.sub (fineToCoarse, u)
            val () = Array.update (selfArr, cu, Array.sub (selfArr, cu) + Vector.sub (self2w, u))
            val () = Array.update (degArr, cu, Array.sub (degArr, cu) + Vector.sub (deg, u))
            val lo = Vector.sub (ptr, u)
            val hi = Vector.sub (ptr, u + 1)
            fun scanK k =
              if k >= hi then ()
              else
                let val v = Vector.sub (nbr, k)
                in
                  if u < v then
                    let
                      val cv = Vector.sub (fineToCoarse, v)
                      val w = Vector.sub (wgt, k)
                    in
                      if cu = cv then
                        Array.update (selfArr, cu, Array.sub (selfArr, cu) + 2.0 * w)
                      else
                        let val (a, b) = if cu < cv then (cu, cv) else (cv, cu)
                        in pairEntries := (a, b, w) :: !pairEntries end
                    end
                  else ();
                  scanK (k + 1)
                end
          in
            scanK lo;
            scanU (u + 1)
          end
      val () = scanU 0
      fun cmpPair ((a1, b1, _), (a2, b2, _)) =
        case Int.compare (a1, a2) of
          EQUAL => Int.compare (b1, b2)
        | ord => ord
      val sorted = ListSort.sort cmpPair (!pairEntries)
      fun merge ([], acc) = List.rev acc
        | merge ((a, b, w) :: tl, []) = merge (tl, [(a, b, w)])
        | merge ((a, b, w) :: tl, (a0, b0, w0) :: acc) =
            if a = a0 andalso b = b0 then merge (tl, (a0, b0, w0 + w) :: acc)
            else merge (tl, (a, b, w) :: (a0, b0, w0) :: acc)
      val merged = merge (sorted, [])
      val counts = Array.array (coarseCount, 0)
      val () = List.app (fn (a, b, _) =>
        (Array.update (counts, a, Array.sub (counts, a) + 1);
         Array.update (counts, b, Array.sub (counts, b) + 1))) merged
      val cPtr = Array.array (coarseCount + 1, 0)
      fun pref (i, acc) =
        if i >= coarseCount then Array.update (cPtr, coarseCount, acc)
        else let val c = Array.sub (counts, i) in Array.update (cPtr, i, acc); pref (i + 1, acc + c) end
      val () = pref (0, 0)
      val totalAdj = Array.sub (cPtr, coarseCount)
      val cur = Array.tabulate (coarseCount, fn i => Array.sub (cPtr, i))
      val cNbr = Array.array (totalAdj, 0)
      val cWgt = Array.array (totalAdj, 0.0)
      val () = List.app (fn (a, b, w) =>
        let
          val pa = Array.sub (cur, a)
          val pb = Array.sub (cur, b)
        in
          Array.update (cur, a, pa + 1);
          Array.update (cNbr, pa, b);
          Array.update (cWgt, pa, w);
          Array.update (cur, b, pb + 1);
          Array.update (cNbr, pb, a);
          Array.update (cWgt, pb, w)
        end) merged
    in
      {
        n = coarseCount,
        ptr = Array.vector cPtr,
        nbr = Array.vector cNbr,
        wgt = Array.vector cWgt,
        deg = Array.vector degArr,
        self2w = Array.vector selfArr,
        total2m = #total2m cg
      }
    end

  fun modularityAux (res : real, weighted : bool, vw : GraphCsr.view, comm : int vector) : real =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val dir = GraphCsr.viewDirection vw
      val () =
        if Vector.length comm <> n then
          GraphError.fail (GraphError.InvalidArgument, "modularity: communityOf vector length mismatch")
        else if not (Real.isFinite res) orelse res < 0.0 then
          GraphError.fail (GraphError.InvalidArgument, "modularity: resolution must be finite and non-negative")
        else ()
      val maxC = Vector.foldl Int.max ~1 comm
    in
      if maxC < 0 then 0.0
      else
        let
          val numC = maxC + 1
          val intra = Array.array (numC, 0.0)
          val sigOut = Array.array (numC, 0.0)
          val sigIn = Array.array (numC, 0.0)
          val totalM = ref 0.0
          val isUndirView = (dir = GraphCsr.Undirected)
          fun scan e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (vw, e) then
                 let
                   val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                   val w = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
                   val cu = Vector.sub (comm, u)
                   val cv = Vector.sub (comm, v)
                   val isD = (not isUndirView) andalso GraphCsr.viewEdgeDirected (vw, e)
                 in
                   checkNonNegWeight w;
                   if w > 0.0 then
                     if not isD then
                       (totalM := !totalM + 2.0 * w;
                        if cu >= 0 then
                          (Array.update (sigOut, cu, Array.sub (sigOut, cu) + w);
                           Array.update (sigIn, cu, Array.sub (sigIn, cu) + w))
                        else ();
                        if cv >= 0 then
                          (Array.update (sigOut, cv, Array.sub (sigOut, cv) + w);
                           Array.update (sigIn, cv, Array.sub (sigIn, cv) + w))
                        else ();
                        if cu >= 0 andalso cu = cv then
                          Array.update (intra, cu, Array.sub (intra, cu) + 2.0 * w)
                        else ())
                     else
                       (totalM := !totalM + w;
                        if cu >= 0 then Array.update (sigOut, cu, Array.sub (sigOut, cu) + w) else ();
                        if cv >= 0 then Array.update (sigIn, cv, Array.sub (sigIn, cv) + w) else ();
                        if cu >= 0 andalso cu = cv then
                          Array.update (intra, cu, Array.sub (intra, cu) + w)
                        else ())
                   else ()
                 end
               else ();
               scan (e + 1))
          val () = scan 0
          val tm = !totalM
        in
          if tm <= 0.0 then 0.0
          else
            let
              val tm2 = tm * tm
              fun sumC (c, acc) =
                if c >= numC then acc
                else
                  let
                    val q = Array.sub (intra, c) / tm -
                            res * (Array.sub (sigOut, c) * Array.sub (sigIn, c)) / tm2
                  in sumC (c + 1, acc + q) end
            in
              sumC (0, 0.0)
            end
        end
    end

  fun modularity {resolution, weighted} (vw, comm) =
    modularityAux (resolution, weighted, vw, comm)

  (* Normalize dense active labels into canonical 0 .. count - 1 sorted by smallest member *)
  fun buildPartitionResult (vw : GraphCsr.view, weighted : bool, resolution : real,
                            origCommRaw : int array, hierarchy : GraphHierarchy.t) : partition_result =
    let
      val n = GraphCsr.viewNodeCount vw
      val groups = IntTable.new 16
      val lists = DynArray.new (16, [] : int list)
      fun scan u =
        if u >= n then ()
        else
          let val cRaw = Array.sub (origCommRaw, u)
          in
            if GraphCsr.viewHasNode (vw, u) andalso cRaw >= 0 then
              case IntTable.find (groups, cRaw) of
                SOME idx =>
                  DynArray.update (lists, idx, u :: DynArray.sub (lists, idx))
              | NONE =>
                  let val idx = DynArray.length lists
                  in
                    IntTable.insert (groups, cRaw, idx);
                    DynArray.push (lists, [u])
                  end
            else ();
            scan (u + 1)
          end
      val () = scan 0
      val k = DynArray.length lists
      val orderedLists = Vector.tabulate (k, fn i => List.rev (DynArray.sub (lists, i)))
      val commVec = Array.array (n, ~1)
      fun assign i =
        if i >= k then ()
        else
          (List.app (fn u => Array.update (commVec, u, i)) (Vector.sub (orderedLists, i));
           assign (i + 1))
      val () = assign 0
      val commOut = Array.vector commVec
      val q = modularityAux (resolution, weighted, vw, commOut)
    in
      {
        communityOf = commOut,
        communities = orderedLists,
        count = k,
        modularity = q,
        hierarchy = hierarchy
      }
    end

  (* ---- Louvain ---- *)

  fun louvain (opts : community_options) (vw : GraphCsr.view) : partition_result =
    let
      val gamma = #resolution opts
      val maxLevels = #maxLevels opts
      val maxIter = #maxIter opts
      val seed = #seed opts
      val weighted = #weighted opts
      val () =
        if not (Real.isFinite gamma) orelse gamma <= 0.0 then
          GraphError.fail (GraphError.InvalidArgument, "louvain: resolution must be > 0.0")
        else if maxLevels < 0 orelse maxIter < 0 then
          GraphError.fail (GraphError.InvalidArgument, "louvain: maxLevels and maxIter must be non-negative")
        else ()
      val (cg0, _, denseToOrig, nOrig) = buildCGraphFromView (vw, weighted)
      val n0 = #n cg0
    in
      if n0 = 0 then
        {
          communityOf = Vector.tabulate (nOrig, fn _ => ~1),
          communities = Vector.fromList [],
          count = 0,
          modularity = 0.0,
          hierarchy = GraphHierarchy.empty ()
        }
      else if #total2m cg0 <= 0.0 then
        let
          val commArr = Array.array (nOrig, ~1)
          fun set i = if i >= n0 then () else (Array.update (commArr, Array.sub (denseToOrig, i), i); set (i + 1))
          val () = set 0
        in
          buildPartitionResult (vw, weighted, 1.0, commArr, GraphHierarchy.flat n0)
        end
      else
        let
          val inv2m = 1.0 / #total2m cg0
          fun localMove (cg : cgraph, rng : Random.gen) : int vector * int * bool * Random.gen =
            let
              val n = #n cg
              val ptr = #ptr cg
              val nbr = #nbr cg
              val wgt = #wgt cg
              val deg = #deg cg
              val comm = Array.tabulate (n, fn i => i)
              val sigTot = Array.tabulate (n, fn i => Vector.sub (deg, i))
              val cSize = Array.array (n, 1)
              val freeComm = DynArray.new (16, 0)
              val order = Array.tabulate (n, fn i => i)
              val rng1 = shuffleArray (order, n, rng)

              val mark = Array.array (n, 0)
              val wTo = Array.array (n, 0.0)
              val candList = DynArray.new (16, 0)
              val stampRef = ref 0
              val anyMovedOverall = ref false

              fun sweep iter =
                if iter >= maxIter then ()
                else
                  let
                    val moved = ref false
                    fun visit idx =
                      if idx >= n then ()
                      else
                        let
                          val v = Array.sub (order, idx)
                          val cOld = Array.sub (comm, v)
                          val kv = Vector.sub (deg, v)
                          val () =
                            (Array.update (sigTot, cOld, Array.sub (sigTot, cOld) - kv);
                             Array.update (cSize, cOld, Array.sub (cSize, cOld) - 1))
                          val st = !stampRef + 1
                          val () = (stampRef := st; DynArray.clear candList)
                          val () =
                            (Array.update (mark, cOld, st);
                             Array.update (wTo, cOld, 0.0);
                             DynArray.push (candList, cOld))
                          val lo = Vector.sub (ptr, v)
                          val hi = Vector.sub (ptr, v + 1)
                          fun accumNeighbors k =
                            if k >= hi then ()
                            else
                              let
                                val u = Vector.sub (nbr, k)
                                val cu = Array.sub (comm, u)
                                val w = Vector.sub (wgt, k)
                              in
                                if Array.sub (mark, cu) = st then
                                  Array.update (wTo, cu, Array.sub (wTo, cu) + w)
                                else
                                  (Array.update (mark, cu, st);
                                   Array.update (wTo, cu, w);
                                   DynArray.push (candList, cu));
                                accumNeighbors (k + 1)
                              end
                          val () = accumNeighbors lo
                          val stayGain = Array.sub (wTo, cOld) - gamma * kv * Array.sub (sigTot, cOld) * inv2m
                          val bestC = ref cOld
                          val bestGain = ref stayGain
                          val nCand = DynArray.length candList
                          fun pick i =
                            if i >= nCand then ()
                            else
                              let
                                val c = DynArray.sub (candList, i)
                                val g = Array.sub (wTo, c) - gamma * kv * Array.sub (sigTot, c) * inv2m
                              in
                                if g > !bestGain + 1.0e~12 * Real.max (1.0, #total2m cg) then
                                  (bestGain := g; bestC := c)
                                else ();
                                pick (i + 1)
                              end
                          val () = pick 0
                          val cTarget =
                            if !bestGain < 0.0 - 1.0e~12 * Real.max (1.0, #total2m cg)
                               andalso Array.sub (cSize, cOld) > 0
                               andalso DynArray.length freeComm > 0
                            then
                              (* Moving to empty community gives gain 0.0 *)
                              (case DynArray.pop freeComm of SOME ec => ec | NONE => !bestC)
                            else !bestC
                        in
                          if cTarget <> cOld then
                            (moved := true;
                             anyMovedOverall := true;
                             if Array.sub (cSize, cOld) = 0 then DynArray.push (freeComm, cOld) else ();
                             Array.update (comm, v, cTarget);
                             Array.update (sigTot, cTarget, Array.sub (sigTot, cTarget) + kv);
                             Array.update (cSize, cTarget, Array.sub (cSize, cTarget) + 1))
                          else
                            (Array.update (sigTot, cOld, Array.sub (sigTot, cOld) + kv);
                             Array.update (cSize, cOld, Array.sub (cSize, cOld) + 1));
                          visit (idx + 1)
                        end
                  in
                    visit 0;
                    if !moved then sweep (iter + 1) else ()
                  end
              val () = sweep 0
              (* Compact community IDs *)
              val remap = Array.array (n, ~1)
              val nextId = ref 0
              val fineToCoarse = Vector.tabulate (n, fn u =>
                let
                  val c = Array.sub (comm, u)
                  val rc = Array.sub (remap, c)
                in
                  if rc >= 0 then rc
                  else
                    let val id = !nextId
                    in nextId := id + 1; Array.update (remap, c, id); id end
                end)
            in
              (fineToCoarse, !nextId, !anyMovedOverall, rng1)
            end

          fun runLevels (lvl, cg : cgraph, rng : Random.gen, levelsRev : GraphHierarchy.level list) =
            if lvl >= maxLevels orelse #n cg <= 1 then List.rev levelsRev
            else
              let
                val (f2c, coarseN, moved, rng') = localMove (cg, rng)
              in
                if not moved orelse coarseN >= #n cg then List.rev levelsRev
                else
                  let
                    val lvlRec = {fineToCoarse = f2c, coarseCount = coarseN}
                    val cgNext = aggregateCGraph (cg, f2c, coarseN)
                  in
                    runLevels (lvl + 1, cgNext, rng', lvlRec :: levelsRev)
                  end
              end

          val levels = runLevels (0, cg0, Random.fromSeed seed, [])
          val hier =
            case levels of
              [] => GraphHierarchy.flat n0
            | _ => GraphHierarchy.fromCoarseningChain levels
          val commArr = Array.array (nOrig, ~1)
          val () =
            let
              val finalMap = Array.tabulate (n0, fn i => i)
              val () = List.app (fn {fineToCoarse, ...} =>
                let
                  fun upd i =
                    if i >= n0 then ()
                    else
                      (Array.update (finalMap, i, Vector.sub (fineToCoarse, Array.sub (finalMap, i)));
                       upd (i + 1))
                in upd 0 end) levels
              fun write i =
                if i >= n0 then ()
                else
                  (Array.update (commArr, Array.sub (denseToOrig, i), Array.sub (finalMap, i));
                   write (i + 1))
            in write 0 end
        in
          buildPartitionResult (vw, weighted, 1.0, commArr, hier)
        end
    end

  (* ---- Leiden (Traag-Waltman-van Eck 2019) ---- *)

  fun leiden (opts : leiden_options) (vw : GraphCsr.view) : partition_result =
    let
      val gamma = #resolution opts
      val theta = #theta opts
      val maxLevels = #maxLevels opts
      val maxIter = #maxIter opts
      val seed = #seed opts
      val weighted = #weighted opts
      val () =
        if not (Real.isFinite gamma) orelse gamma <= 0.0 then
          GraphError.fail (GraphError.InvalidArgument, "leiden: resolution must be > 0.0")
        else if not (Real.isFinite theta) orelse theta <= 0.0 then
          GraphError.fail (GraphError.InvalidArgument, "leiden: theta must be > 0.0")
        else if maxLevels < 0 orelse maxIter < 0 then
          GraphError.fail (GraphError.InvalidArgument, "leiden: maxLevels and maxIter must be non-negative")
        else ()
      val (cg0, _, denseToOrig, nOrig) = buildCGraphFromView (vw, weighted)
      val n0 = #n cg0
    in
      if n0 = 0 then
        {
          communityOf = Vector.tabulate (nOrig, fn _ => ~1),
          communities = Vector.fromList [],
          count = 0,
          modularity = 0.0,
          hierarchy = GraphHierarchy.empty ()
        }
      else if #total2m cg0 <= 0.0 then
        let
          val commArr = Array.array (nOrig, ~1)
          fun set i = if i >= n0 then () else (Array.update (commArr, Array.sub (denseToOrig, i), i); set (i + 1))
          val () = set 0
        in
          buildPartitionResult (vw, weighted, 1.0, commArr, GraphHierarchy.flat n0)
        end
      else
        let
          val total2m = #total2m cg0
          val inv2m = 1.0 / total2m

          fun leidenLevel (cg : cgraph, initComm : int array, rng : Random.gen)
              : int vector * int * int array * bool * Random.gen =
            let
              val n = #n cg
              val ptr = #ptr cg
              val nbr = #nbr cg
              val wgt = #wgt cg
              val deg = #deg cg

              (* Phase 1: Queue-based Fast Local Moving *)
              val comm = Array.tabulate (n, fn i => Array.sub (initComm, i))
              val sigTot = Array.array (n, 0.0)
              val cSize = Array.array (n, 0)
              val () =
                let
                  fun initStats i =
                    if i >= n then ()
                    else
                      let val c = Array.sub (comm, i)
                      in
                        Array.update (sigTot, c, Array.sub (sigTot, c) + Vector.sub (deg, i));
                        Array.update (cSize, c, Array.sub (cSize, c) + 1);
                        initStats (i + 1)
                      end
                in initStats 0 end
              val freeComm = DynArray.new (16, 0)
              val () =
                let
                  fun findFree c =
                    if c >= n then ()
                    else (if Array.sub (cSize, c) = 0 then DynArray.push (freeComm, c) else (); findFree (c + 1))
                in findFree 0 end

              val order = Array.tabulate (n, fn i => i)
              val rng1 = shuffleArray (order, n, rng)
              val capQ = n + 1
              val qArr = Array.array (capQ, 0)
              val qHead = ref 0
              val qTail = ref 0
              val inQ = Array.array (n, false)
              fun pushQ u =
                if Array.sub (inQ, u) then ()
                else
                  let val t = !qTail
                  in
                    Array.update (qArr, t, u);
                    Array.update (inQ, u, true);
                    qTail := (t + 1) mod capQ
                  end
              fun popQ () =
                if !qHead = !qTail then NONE
                else
                  let
                    val h = !qHead
                    val u = Array.sub (qArr, h)
                  in
                    qHead := (h + 1) mod capQ;
                    Array.update (inQ, u, false);
                    SOME u
                  end
              val () =
                let fun fill i = if i >= n then () else (pushQ (Array.sub (order, i)); fill (i + 1))
                in fill 0 end

              val mark = Array.array (n, 0)
              val wTo = Array.array (n, 0.0)
              val candList = DynArray.new (16, 0)
              val stampRef = ref 0
              val visitBudget = Int.max (n, maxIter * n)
              val visits = ref 0
              val anyMoved = ref false

              fun fastLocalMove () =
                if !visits >= visitBudget then ()
                else
                  case popQ () of
                    NONE => ()
                  | SOME v =>
                      let
                        val () = visits := !visits + 1
                        val cOld = Array.sub (comm, v)
                        val kv = Vector.sub (deg, v)
                        val () =
                          (Array.update (sigTot, cOld, Array.sub (sigTot, cOld) - kv);
                           Array.update (cSize, cOld, Array.sub (cSize, cOld) - 1))
                        val st = !stampRef + 1
                        val () = (stampRef := st; DynArray.clear candList)
                        val () =
                          (Array.update (mark, cOld, st);
                           Array.update (wTo, cOld, 0.0);
                           DynArray.push (candList, cOld))
                        val lo = Vector.sub (ptr, v)
                        val hi = Vector.sub (ptr, v + 1)
                        fun scanNbr k =
                          if k >= hi then ()
                          else
                            let
                              val u = Vector.sub (nbr, k)
                              val cu = Array.sub (comm, u)
                              val w = Vector.sub (wgt, k)
                            in
                              if Array.sub (mark, cu) = st then
                                Array.update (wTo, cu, Array.sub (wTo, cu) + w)
                              else
                                (Array.update (mark, cu, st);
                                 Array.update (wTo, cu, w);
                                 DynArray.push (candList, cu));
                              scanNbr (k + 1)
                            end
                        val () = scanNbr lo
                        val stayGain = Array.sub (wTo, cOld) - gamma * kv * Array.sub (sigTot, cOld) * inv2m
                        val bestC = ref cOld
                        val bestGain = ref stayGain
                        val nCand = DynArray.length candList
                        fun pick i =
                          if i >= nCand then ()
                          else
                            let
                              val c = DynArray.sub (candList, i)
                              val g = Array.sub (wTo, c) - gamma * kv * Array.sub (sigTot, c) * inv2m
                            in
                              if g > !bestGain + 1.0e~12 * Real.max (1.0, total2m) then
                                (bestGain := g; bestC := c)
                              else ();
                              pick (i + 1)
                            end
                        val () = pick 0
                        val cTarget =
                          if !bestGain < ~1.0e~12 * Real.max (1.0, total2m)
                             andalso Array.sub (cSize, cOld) > 0
                             andalso DynArray.length freeComm > 0
                          then
                            (case DynArray.pop freeComm of SOME ec => ec | NONE => !bestC)
                          else !bestC
                      in
                        if cTarget <> cOld then
                          (anyMoved := true;
                           if Array.sub (cSize, cOld) = 0 then DynArray.push (freeComm, cOld) else ();
                           Array.update (comm, v, cTarget);
                           Array.update (sigTot, cTarget, Array.sub (sigTot, cTarget) + kv);
                           Array.update (cSize, cTarget, Array.sub (cSize, cTarget) + 1);
                           let
                             fun pushNbrs k =
                               if k >= hi then ()
                               else
                                 let val u = Vector.sub (nbr, k)
                                 in if Array.sub (comm, u) <> cTarget then pushQ u else (); pushNbrs (k + 1) end
                           in pushNbrs lo end)
                        else
                          (Array.update (sigTot, cOld, Array.sub (sigTot, cOld) + kv);
                           Array.update (cSize, cOld, Array.sub (cSize, cOld) + 1));
                        fastLocalMove ()
                      end
              val () = fastLocalMove ()

              (* Phase 2: Leiden Constrained Refinement (guarantees connected subcommunities) *)
              val commNodes = Array.array (n, [] : int list)
              val () =
                let fun grp i = if i >= n then () else
                      let val c = Array.sub (comm, i)
                      in Array.update (commNodes, c, i :: Array.sub (commNodes, c)); grp (i + 1) end
                in grp 0 end

              val refOf = Array.tabulate (n, fn i => i)
              val refSize = Array.array (n, 1)
              val refDeg = Array.tabulate (n, fn i => Vector.sub (deg, i))
              val subExt = Array.array (n, 0.0)
              val extInC = Array.array (n, 0.0)

              (* Compute extInC[v] = edge weight from v to other nodes in comm[v] *)
              val () =
                let
                  fun calcExt v =
                    if v >= n then ()
                    else
                      let
                        val cv = Array.sub (comm, v)
                        val lo = Vector.sub (ptr, v)
                        val hi = Vector.sub (ptr, v + 1)
                        fun sumW (k, acc) =
                          if k >= hi then acc
                          else
                            let val u = Vector.sub (nbr, k)
                            in
                              if Array.sub (comm, u) = cv then sumW (k + 1, acc + Vector.sub (wgt, k))
                              else sumW (k + 1, acc)
                            end
                        val e = sumW (lo, 0.0)
                      in
                        Array.update (extInC, v, e);
                        Array.update (subExt, v, e);
                        calcExt (v + 1)
                      end
                in calcExt 0 end

              val rngRef = ref rng1
              val cNodesBuf = Array.array (n, 0)
              val refMark = Array.array (n, 0)
              val wToRef = Array.array (n, 0.0)
              val refCands = DynArray.new (16, 0)
              val refStamp = ref 0

              fun refineCommunity c =
                let
                  val nodes = Array.sub (commNodes, c)
                  val kLen = List.length nodes
                in
                  if kLen <= 1 then ()
                  else
                    let
                      val cVol = Array.sub (sigTot, c)
                      val _ =
                        let
                          fun fill (_, []) = ()
                            | fill (i, x :: xs) = (Array.update (cNodesBuf, i, x); fill (i + 1, xs))
                        in fill (0, nodes) end
                      val () = rngRef := shuffleArray (cNodesBuf, kLen, !rngRef)
                      fun step i =
                        if i >= kLen then ()
                        else
                          let
                            val v = Array.sub (cNodesBuf, i)
                            val rv = Array.sub (refOf, v)
                          in
                            if Array.sub (refSize, rv) = 1 then
                              let
                                val kv = Vector.sub (deg, v)
                                val reqV = gamma * kv * (cVol - kv) * inv2m - 1.0e~12
                              in
                                if Array.sub (extInC, v) >= reqV then
                                  let
                                    val st = !refStamp + 1
                                    val () = (refStamp := st; DynArray.clear refCands)
                                    val lo = Vector.sub (ptr, v)
                                    val hi = Vector.sub (ptr, v + 1)
                                    fun collect k =
                                      if k >= hi then ()
                                      else
                                        let
                                          val u = Vector.sub (nbr, k)
                                          val ru = Array.sub (refOf, u)
                                        in
                                          if Array.sub (comm, u) = c andalso ru <> rv then
                                            let val w = Vector.sub (wgt, k)
                                            in
                                              if Array.sub (refMark, ru) = st then
                                                Array.update (wToRef, ru, Array.sub (wToRef, ru) + w)
                                              else
                                                (Array.update (refMark, ru, st);
                                                 Array.update (wToRef, ru, w);
                                                 DynArray.push (refCands, ru))
                                            end
                                          else ();
                                          collect (k + 1)
                                        end
                                    val () = collect lo
                                    val nC = DynArray.length refCands
                                    val validRev = ref ([] : (int * real) list)
                                    val maxDQ = ref ~1.0e100
                                    fun evalCand j =
                                      if j >= nC then ()
                                      else
                                        let
                                          val s = DynArray.sub (refCands, j)
                                          val rs = Array.sub (refDeg, s)
                                          val reqS = gamma * rs * (cVol - rs) * inv2m - 1.0e~12
                                        in
                                          if Array.sub (subExt, s) >= reqS then
                                            let
                                              val ws = Array.sub (wToRef, s)
                                              val dq = ws - gamma * kv * rs * inv2m
                                            in
                                              if dq >= ~1.0e~12 then
                                                (validRev := (s, dq) :: !validRev;
                                                 if dq > !maxDQ then maxDQ := dq else ())
                                              else ()
                                            end
                                          else ();
                                          evalCand (j + 1)
                                        end
                                    val () = evalCand 0
                                  in
                                    case !validRev of
                                      [] => ()
                                    | cands =>
                                        let
                                          val scale = Real.max (1.0e~12, theta * Real.max (1.0, total2m * 0.5))
                                          val mDQ = !maxDQ
                                          val weights = List.map (fn (s, dq) =>
                                            let val x = Real.min (50.0, Real.max (~50.0, (dq - mDQ) / scale))
                                            in (s, Math.exp x) end) cands
                                          val wSum = List.foldl (fn ((_, wt), acc) => acc + wt) 0.0 weights
                                          val (uRand, g') = Random.real (!rngRef)
                                          val () = rngRef := g'
                                          val target = uRand * wSum
                                          fun pickWeighted ([], lastS, _) = lastS
                                            | pickWeighted ((s, wt) :: tl, _, acc) =
                                                let val acc' = acc + wt
                                                in if acc' >= target then s else pickWeighted (tl, s, acc') end
                                          val chosenS = pickWeighted (weights, #1 (hd weights), 0.0)
                                          val wsChosen = Array.sub (wToRef, chosenS)
                                        in
                                          Array.update (refOf, v, chosenS);
                                          Array.update (refSize, chosenS, Array.sub (refSize, chosenS) + 1);
                                          Array.update (refSize, rv, 0);
                                          Array.update (refDeg, chosenS, Array.sub (refDeg, chosenS) + kv);
                                          Array.update (subExt, chosenS,
                                            Array.sub (subExt, chosenS) + Array.sub (extInC, v) - 2.0 * wsChosen)
                                        end
                                  end
                                else ()
                              end
                            else ();
                            step (i + 1)
                          end
                    in
                      step 0
                    end
                end
              val () =
                let fun loopC c = if c >= n then () else (refineCommunity c; loopC (c + 1))
                in loopC 0 end

              (* Compact refined partition into coarse nodes 0 .. coarseN - 1 *)
              val remapRef = Array.array (n, ~1)
              val nextRef = ref 0
              val fineToCoarse = Vector.tabulate (n, fn u =>
                let
                  val r = Array.sub (refOf, u)
                  val rc = Array.sub (remapRef, r)
                in
                  if rc >= 0 then rc
                  else
                    let val id = !nextRef
                    in nextRef := id + 1; Array.update (remapRef, r, id); id end
                end)
              val coarseN = !nextRef

              (* Map each coarse node to its compactified Phase-1 community *)
              val remapC = Array.array (n, ~1)
              val nextC = ref 0
              val coarseInitComm = Array.array (coarseN, 0)
              val () =
                let
                  fun assign u =
                    if u >= n then ()
                    else
                      let
                        val c = Array.sub (comm, u)
                        val rc =
                          let val x = Array.sub (remapC, c)
                          in
                            if x >= 0 then x
                            else let val id = !nextC in nextC := id + 1; Array.update (remapC, c, id); id end
                          end
                      in
                        Array.update (coarseInitComm, Vector.sub (fineToCoarse, u), rc);
                        assign (u + 1)
                      end
                in assign 0 end
            in
              (fineToCoarse, coarseN, coarseInitComm, !anyMoved, !rngRef)
            end

          fun runLevels (lvl, cg : cgraph, initComm : int array, rng : Random.gen,
                         levelsRev : GraphHierarchy.level list) =
            if lvl >= maxLevels orelse #n cg <= 1 then (List.rev levelsRev, initComm)
            else
              let
                val (f2c, coarseN, nextInitComm, moved, rng') = leidenLevel (cg, initComm, rng)
              in
                if coarseN >= #n cg andalso not moved then
                  (List.rev levelsRev, initComm)
                else if coarseN >= #n cg then
                  (List.rev levelsRev, nextInitComm)
                else
                  let
                    val lvlRec = {fineToCoarse = f2c, coarseCount = coarseN}
                    val cgNext = aggregateCGraph (cg, f2c, coarseN)
                  in
                    runLevels (lvl + 1, cgNext, nextInitComm, rng', lvlRec :: levelsRev)
                  end
              end

          val init0 = Array.tabulate (n0, fn i => i)
          val (levels, topComm) = runLevels (0, cg0, init0, Random.fromSeed seed, [])
          val hier =
            case levels of
              [] => GraphHierarchy.flat n0
            | _ => GraphHierarchy.fromCoarseningChain levels
          val rawComm0 = Array.tabulate (n0, fn i => i)
          val () = List.app (fn {fineToCoarse, ...} =>
            let
              fun upd i =
                if i >= n0 then ()
                else
                  (Array.update (rawComm0, i, Vector.sub (fineToCoarse, Array.sub (rawComm0, i)));
                   upd (i + 1))
            in upd 0 end) levels
          val finalComm0 = Array.tabulate (n0, fn i => Array.sub (topComm, Array.sub (rawComm0, i)))

          (* Strict connectivity enforcement via iterative BFS within each community *)
          val visited = Array.array (n0, false)
          val qArr = Array.array (n0, 0)
          val splitComm0 = Array.array (n0, 0)
          val nextCid = ref 0
          val ptr0 = #ptr cg0
          val nbr0 = #nbr cg0
          fun enforceConn u =
            if u >= n0 then ()
            else if Array.sub (visited, u) then enforceConn (u + 1)
            else
              let
                val targetC = Array.sub (finalComm0, u)
                val cid = !nextCid
                val () = nextCid := cid + 1
                val head = ref 0
                val tail = ref 1
                val () =
                  (Array.update (visited, u, true);
                   Array.update (splitComm0, u, cid);
                   Array.update (qArr, 0, u))
                fun bfs () =
                  if !head >= !tail then ()
                  else
                    let
                      val x = Array.sub (qArr, !head)
                      val () = head := !head + 1
                      val lo = Vector.sub (ptr0, x)
                      val hi = Vector.sub (ptr0, x + 1)
                      fun scan k =
                        if k >= hi then ()
                        else
                          let val y = Vector.sub (nbr0, k)
                          in
                            if not (Array.sub (visited, y)) andalso Array.sub (finalComm0, y) = targetC then
                              (Array.update (visited, y, true);
                               Array.update (splitComm0, y, cid);
                               Array.update (qArr, !tail, y);
                               tail := !tail + 1)
                            else ();
                            scan (k + 1)
                          end
                    in scan lo; bfs () end
              in
                bfs ();
                enforceConn (u + 1)
              end
          val () = enforceConn 0
          val commArr = Array.array (nOrig, ~1)
          val () =
            let fun wr i = if i >= n0 then () else (Array.update (commArr, Array.sub (denseToOrig, i), Array.sub (splitComm0, i)); wr (i + 1))
            in wr 0 end
        in
          buildPartitionResult (vw, weighted, 1.0, commArr, hier)
        end
    end

  (* ---- Label Propagation (LPA) ---- *)

  fun labelPropagation {maxIter : int, seed : Word64.word, weighted : bool}
      (vw : GraphCsr.view) : partition_result =
    let
      val () =
        if maxIter < 0 then
          GraphError.fail (GraphError.InvalidArgument, "labelPropagation: maxIter must be non-negative")
        else ()
      val (cg, _, denseToOrig, nOrig) = buildCGraphFromView (vw, weighted)
      val n0 = #n cg
    in
      if n0 = 0 then
        {
          communityOf = Vector.tabulate (nOrig, fn _ => ~1),
          communities = Vector.fromList [],
          count = 0,
          modularity = 0.0,
          hierarchy = GraphHierarchy.empty ()
        }
      else
        let
          val ptr = #ptr cg
          val nbr = #nbr cg
          val wgt = #wgt cg
          val lbl = Array.tabulate (n0, fn i => i)
          val order = Array.tabulate (n0, fn i => i)
          val mark = Array.array (n0, 0)
          val scores = Array.array (n0, 0.0)
          val cands = DynArray.new (16, 0)
          val stampRef = ref 0

          fun sweep (iter, rng) =
            if iter >= maxIter then ()
            else
              let
                val rng1 = shuffleArray (order, n0, rng)
                val rngRef = ref rng1
                val changed = ref false
                fun step idx =
                  if idx >= n0 then ()
                  else
                    let
                      val u = Array.sub (order, idx)
                      val lo = Vector.sub (ptr, u)
                      val hi = Vector.sub (ptr, u + 1)
                    in
                      if lo < hi then
                        let
                          val st = !stampRef + 1
                          val () = (stampRef := st; DynArray.clear cands)
                          fun accum k =
                            if k >= hi then ()
                            else
                              let
                                val v = Vector.sub (nbr, k)
                                val lv = Array.sub (lbl, v)
                                val w = Vector.sub (wgt, k)
                              in
                                if Array.sub (mark, lv) = st then
                                  Array.update (scores, lv, Array.sub (scores, lv) + w)
                                else
                                  (Array.update (mark, lv, st);
                                   Array.update (scores, lv, w);
                                   DynArray.push (cands, lv));
                                accum (k + 1)
                              end
                          val () = accum lo
                          val nc = DynArray.length cands
                          val bestW = ref ~1.0
                          val ties = ref ([] : int list)
                          fun pick i =
                            if i >= nc then ()
                            else
                              let
                                val l = DynArray.sub (cands, i)
                                val s = Array.sub (scores, l)
                              in
                                if s > !bestW + 1.0e~12 then
                                  (bestW := s; ties := [l])
                                else if Real.abs (s - !bestW) <= 1.0e~12 then
                                  ties := l :: !ties
                                else ();
                                pick (i + 1)
                              end
                          val () = pick 0
                          val tList = !ties
                          val chosen =
                            case tList of
                              [x] => x
                            | xs =>
                                let
                                  val (pickIdx, rng') = Random.int (0, length xs - 1) (!rngRef)
                                in
                                  rngRef := rng';
                                  List.nth (xs, pickIdx)
                                end
                        in
                          if chosen <> Array.sub (lbl, u) then
                            (Array.update (lbl, u, chosen); changed := true)
                          else ();
                          step (idx + 1)
                        end
                      else step (idx + 1)
                    end
                val () = step 0
              in
                if !changed then sweep (iter + 1, !rngRef) else ()
              end
          val () = sweep (0, Random.fromSeed seed)
          val commArr = Array.array (nOrig, ~1)
          val () =
            let fun wr i = if i >= n0 then () else (Array.update (commArr, Array.sub (denseToOrig, i), Array.sub (lbl, i)); wr (i + 1))
            in wr 0 end
        in
          buildPartitionResult (vw, weighted, 1.0, commArr, GraphHierarchy.flat n0)
        end
    end

  (* ---- Girvan-Newman ---- *)

  fun girvanNewman {k : int option, weighted : bool} (vw : GraphCsr.view) =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val (_, origToDense, denseToOrig, nAct) = activeInfo vw
      val () =
        case k of
          NONE => ()
        | SOME targetK =>
            if targetK <= 0 then
              GraphError.fail (GraphError.InvalidArgument, "girvanNewman: target k must be positive")
            else ()
    in
      if nAct = 0 then
        let
          val emptyRes : partition_result = {
            communityOf = Vector.tabulate (n, fn _ => ~1),
            communities = Vector.fromList [],
            count = 0,
            modularity = 0.0,
            hierarchy = GraphHierarchy.empty ()
          }
        in
          {best = emptyRes, dendrogram = GraphHierarchy.empty (), levels = []}
        end
      else
        let
          val alive = Array.array (m, true)
          val activeEdgesInit = ref 0
          val () =
            let fun scan e = if e >= m then () else
                  (if GraphCsr.viewHasEdge (vw, e) then
                     let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                     in
                       if weighted andalso GraphCsr.viewEdgeWeight (vw, e) <= 0.0 then
                         GraphError.fail (GraphError.InvalidArgument, "girvanNewman: weighted requires positive weights")
                       else ();
                       if u <> v then activeEdgesInit := !activeEdgesInit + 1
                       else Array.update (alive, e, false)
                     end
                   else Array.update (alive, e, false);
                   scan (e + 1))
            in scan 0 end

          val levelsRev = ref ([] : {count : int, modularity : real, communityOf : int vector} list)
          fun loop (remEdges, stepIdx) =
            let
              val curVw = GraphCsr.filterEdges (fn e => Array.sub (alive, e)) vw
              val comp = GraphTraverse.wcc curVw
              val cnt = #count comp
              val cVec = #componentOf comp
              val q = modularityAux (1.0, weighted, vw, cVec)
              val () = levelsRev := {count = cnt, modularity = q, communityOf = cVec} :: !levelsRev
              val doneTarget =
                case k of
                  NONE => false
                | SOME tk => cnt >= tk
            in
              if remEdges <= 0 orelse cnt >= nAct orelse doneTarget then ()
              else
                let
                  val btw = GraphCentrality.betweennessExact {normalized = false, weighted = weighted} curVw
                  val eScores = #edges btw
                  val bestE = ref ~1
                  val bestScore = ref ~1.0
                  fun pickE e =
                    if e >= m then ()
                    else
                      (if Array.sub (alive, e) then
                         let val s = Vector.sub (eScores, e)
                         in if s > !bestScore then (bestScore := s; bestE := e) else () end
                       else ();
                       pickE (e + 1))
                  val () = pickE 0
                in
                  if !bestE < 0 then ()
                  else
                    (Array.update (alive, !bestE, false);
                     loop (remEdges - 1, stepIdx + 1))
                end
            end
          val () = loop (!activeEdgesInit, 0)
          val levels = List.rev (!levelsRev)

          (* Build dendrogram from split history in reverse *)
          val mergesRev = ref ([] : GraphHierarchy.dendrogram_merge list)
          val nextCid = ref nAct
          val leafCluster = Array.tabulate (nAct, fn i => i)
          val totalLevels = length levels
          fun mergeBack ([], _) = ()
            | mergeBack (lvl :: rest, heightInt) =
                let
                  val cVec = #communityOf lvl
                  val compMap = IntTable.new 16
                  val h = Real.fromInt heightInt
                  fun scan i =
                    if i >= nAct then ()
                    else
                      let
                        val u = Array.sub (denseToOrig, i)
                        val compId = Vector.sub (cVec, u)
                        val curC = Array.sub (leafCluster, i)
                      in
                        case IntTable.find (compMap, compId) of
                          NONE => IntTable.insert (compMap, compId, curC)
                        | SOME repC =>
                            if repC <> curC then
                              let
                                val newC = !nextCid
                                val () = nextCid := newC + 1
                              in
                                mergesRev := {left = repC, right = curC, height = h} :: !mergesRev;
                                IntTable.insert (compMap, compId, newC);
                                let
                                  fun updateAll j =
                                    if j >= nAct then ()
                                    else
                                      (if Array.sub (leafCluster, j) = repC orelse Array.sub (leafCluster, j) = curC
                                       then Array.update (leafCluster, j, newC)
                                       else ();
                                       updateAll (j + 1))
                                in updateAll 0 end
                              end
                            else ();
                        scan (i + 1)
                      end
                in
                  scan 0;
                  mergeBack (rest, heightInt + 1)
                end
          val () = mergeBack (List.rev levels, 1)
          (* Merge any initially disconnected components at top height *)
          val () =
            let
              val hTop = Real.fromInt (totalLevels + 1)
              val root0 = Array.sub (leafCluster, 0)
              fun mergeTop (i, curRoot) =
                if i >= nAct then ()
                else
                  let val ci = Array.sub (leafCluster, i)
                  in
                    if ci = curRoot then mergeTop (i + 1, curRoot)
                    else
                      let
                        val newC = !nextCid
                        val () = nextCid := newC + 1
                      in
                        mergesRev := {left = curRoot, right = ci, height = hTop} :: !mergesRev;
                        let
                          fun upd j =
                            if j >= nAct then ()
                            else
                              (if Array.sub (leafCluster, j) = curRoot orelse Array.sub (leafCluster, j) = ci
                               then Array.update (leafCluster, j, newC)
                               else ();
                               upd (j + 1))
                        in upd 0 end;
                        mergeTop (i + 1, newC)
                      end
                  end
            in mergeTop (1, root0) end

          val dendrogram = GraphHierarchy.fromDendrogram {leafCount = nAct, merges = List.rev (!mergesRev)}
          val bestLvl =
            case k of
              SOME _ => List.last levels
            | NONE =>
                List.foldl (fn (l, best) =>
                  if #modularity l > #modularity best then l else best) (hd levels) (tl levels)
          val bestArr = Array.tabulate (n, fn u => Vector.sub (#communityOf bestLvl, u))
          val bestRes = buildPartitionResult (vw, weighted, 1.0, bestArr, dendrogram)
        in
          {best = bestRes, dendrogram = dendrogram, levels = levels}
        end
    end

  (* ---- Spectral Clustering (via SparseEigen.eigsh) ---- *)

  fun buildLaplacian (cg : cgraph, normalized : bool) : SparseMat.f64 =
    let
      val n = #n cg
      val ptr = #ptr cg
      val nbr = #nbr cg
      val wgt = #wgt cg
      val deg = #deg cg
      val self2w = #self2w cg
      val adjDeg = Vector.tabulate (n, fn i => Vector.sub (deg, i) - Vector.sub (self2w, i))
      val cb = SparseBuild.CooBuilder.create TensorDtype.f64 (n, n)
      fun addRow u =
        if u >= n then ()
        else
          let
            val du = Vector.sub (adjDeg, u)
            val lo = Vector.sub (ptr, u)
            val hi = Vector.sub (ptr, u + 1)
          in
            if normalized then
              if du > 0.0 then
                (SparseBuild.CooBuilder.push (cb, u, u, 1.0);
                 let
                   val invSqrtU = 1.0 / Math.sqrt du
                   fun addNbr k =
                     if k >= hi then ()
                     else
                       let
                         val v = Vector.sub (nbr, k)
                         val dv = Vector.sub (adjDeg, v)
                         val w = Vector.sub (wgt, k)
                       in
                         if dv > 0.0 andalso w > 0.0 then
                           SparseBuild.CooBuilder.push (cb, u, v, ~(w * invSqrtU / Math.sqrt dv))
                         else ();
                         addNbr (k + 1)
                       end
                 in addNbr lo end)
              else ()
            else
              (SparseBuild.CooBuilder.push (cb, u, u, du);
               let
                 fun addNbr k =
                   if k >= hi then ()
                   else
                     let
                       val v = Vector.sub (nbr, k)
                       val w = Vector.sub (wgt, k)
                     in
                       if w > 0.0 then SparseBuild.CooBuilder.push (cb, u, v, ~w) else ();
                       addNbr (k + 1)
                     end
               in addNbr lo end);
            addRow (u + 1)
          end
      val () = addRow 0
    in
      SparseBuild.CooBuilder.toCsr SparseBuild.Sum cb
    end

  fun spectralBipartition {normalized : bool, tol : real, maxIter : int, seed : Word64.word, weighted : bool}
      (vw : GraphCsr.view) : partition_result =
    let
      val () =
        if not (Real.isFinite tol) orelse tol <= 0.0 orelse maxIter < 0 then
          GraphError.fail (GraphError.InvalidArgument, "spectralBipartition: invalid tol or maxIter")
        else ()
      val (cg, _, denseToOrig, nOrig) = buildCGraphFromView (vw, weighted)
      val n0 = #n cg
    in
      if n0 = 0 then
        {
          communityOf = Vector.tabulate (nOrig, fn _ => ~1),
          communities = Vector.fromList [],
          count = 0,
          modularity = 0.0,
          hierarchy = GraphHierarchy.empty ()
        }
      else if n0 = 1 then
        let
          val commArr = Array.array (nOrig, ~1)
          val () = Array.update (commArr, Array.sub (denseToOrig, 0), 0)
        in
          buildPartitionResult (vw, weighted, 1.0, commArr, GraphHierarchy.flat 1)
        end
      else
        let
          val lap = buildLaplacian (cg, normalized)
          val eig = SparseEigen.eigsh {
            k = 2, which = SparseEigen.SmallestAlg, tol = tol,
            maxIter = Int.max (1, maxIter), ncv = NONE,
            mode = SparseEigen.ModeRegular, seed = seed
          } {a = lap, b = NONE}
          val vecs = #vectors eig
          val dCols = case Tensor.shape vecs of [_, c] => c | _ => 0
          val fiedler =
            if dCols >= 2 then
              Tensor.toVector (Tensor.contiguous (Tensor.slice (vecs, [Tensor.All, Tensor.Idx 1])))
            else
              Tensor.toVector (Tensor.contiguous (Tensor.slice (vecs, [Tensor.All, Tensor.Idx 0])))
          (* Sort vertices by Fiedler value and pick sweep cut minimizing normalized/ratio cut *)
          val sorted = Array.tabulate (n0, fn i => i)
          val () = ArraySort.sort (fn (a, b) =>
            case Real.compare (Vector.sub (fiedler, a), Vector.sub (fiedler, b)) of
              EQUAL => Int.compare (a, b)
            | ord => ord) sorted
          val posOf = Array.array (n0, 0)
          val () =
            let fun set i = if i >= n0 then () else (Array.update (posOf, Array.sub (sorted, i), i); set (i + 1))
            in set 0 end
          val ptr = #ptr cg
          val nbr = #nbr cg
          val wgt = #wgt cg
          val deg = #deg cg
          val self2w = #self2w cg
          val adjDeg = Vector.tabulate (n0, fn i => Vector.sub (deg, i) - Vector.sub (self2w, i))
          val totalVol = Vector.foldl op+ 0.0 adjDeg

          val cutVal = ref 0.0
          val volA = ref 0.0
          val bestSplit = ref 1
          val bestScore = ref Real.posInf
          fun sweep idx =
            if idx >= n0 - 1 then ()
            else
              let
                val u = Array.sub (sorted, idx)
                val () = volA := !volA + Vector.sub (adjDeg, u)
                val lo = Vector.sub (ptr, u)
                val hi = Vector.sub (ptr, u + 1)
                fun updCut k =
                  if k >= hi then ()
                  else
                    let
                      val v = Vector.sub (nbr, k)
                      val w = Vector.sub (wgt, k)
                    in
                      if Array.sub (posOf, v) <= idx then cutVal := !cutVal - w
                      else cutVal := !cutVal + w;
                      updCut (k + 1)
                    end
                val () = updCut lo
                val va = !volA
                val vb = totalVol - va
                val score =
                  if normalized then
                    let val denom = Real.min (va, vb)
                    in if denom > 0.0 then !cutVal / denom else !cutVal end
                  else
                    let val sz = Real.fromInt (Int.min (idx + 1, n0 - idx - 1))
                    in !cutVal / sz end
              in
                if score < !bestScore then (bestScore := score; bestSplit := idx + 1) else ();
                sweep (idx + 1)
              end
          val () = sweep 0
          val split = !bestSplit
          val commArr = Array.array (nOrig, ~1)
          fun assign idx =
            if idx >= n0 then ()
            else
              let
                val u = Array.sub (sorted, idx)
                val c = if idx < split then 0 else 1
              in
                Array.update (commArr, Array.sub (denseToOrig, u), c);
                assign (idx + 1)
              end
          val () = assign 0
        in
          buildPartitionResult (vw, weighted, 1.0, commArr, GraphHierarchy.flat n0)
        end
    end

  fun spectralKWay {k : int, normalized : bool, tol : real, maxIter : int, seed : Word64.word, weighted : bool}
      (vw : GraphCsr.view) : partition_result =
    let
      val () =
        if k <= 0 orelse not (Real.isFinite tol) orelse tol <= 0.0 orelse maxIter < 0 then
          GraphError.fail (GraphError.InvalidArgument, "spectralKWay: invalid k, tol, or maxIter")
        else ()
      val (cg, _, denseToOrig, nOrig) = buildCGraphFromView (vw, weighted)
      val n0 = #n cg
    in
      if n0 = 0 then
        {
          communityOf = Vector.tabulate (nOrig, fn _ => ~1),
          communities = Vector.fromList [],
          count = 0,
          modularity = 0.0,
          hierarchy = GraphHierarchy.empty ()
        }
      else if k = 1 orelse n0 = 1 then
        let
          val commArr = Array.array (nOrig, ~1)
          fun set i = if i >= n0 then () else (Array.update (commArr, Array.sub (denseToOrig, i), 0); set (i + 1))
          val () = set 0
        in
          buildPartitionResult (vw, weighted, 1.0, commArr, GraphHierarchy.flat n0)
        end
      else if k >= n0 then
        let
          val commArr = Array.array (nOrig, ~1)
          fun set i = if i >= n0 then () else (Array.update (commArr, Array.sub (denseToOrig, i), i); set (i + 1))
          val () = set 0
        in
          buildPartitionResult (vw, weighted, 1.0, commArr, GraphHierarchy.flat n0)
        end
      else
        let
          val lap = buildLaplacian (cg, normalized)
          val eig = SparseEigen.eigsh {
            k = k, which = SparseEigen.SmallestAlg, tol = tol,
            maxIter = Int.max (1, maxIter), ncv = NONE,
            mode = SparseEigen.ModeRegular, seed = seed
          } {a = lap, b = NONE}
          val vecs = #vectors eig
          val d = case Tensor.shape vecs of [_, c] => c | _ => 0
          val vecsRv = Tensor.toRealVector (Tensor.contiguous vecs)
          (* Row-normalize embedding points (Ng-Jordan-Weiss when normalized = true) *)
          val pts = Array.tabulate (n0, fn i =>
            let
              val row = Array.tabulate (d, fn j => RealVector.sub (vecsRv, i * d + j))
            in
              if normalized then
                let
                  val sq = Array.foldl (fn (x, acc) => acc + x * x) 0.0 row
                  val nm = Math.sqrt sq
                in
                  if nm > 1.0e~12 then
                    let fun sc j = if j >= d then () else (Array.update (row, j, Array.sub (row, j) / nm); sc (j + 1))
                    in sc 0 end
                  else ()
                end
              else ();
              row
            end)
          fun sqDist (a : real array, b : real array) : real =
            let
              fun lp (j, acc) =
                if j >= d then acc
                else let val diff = Array.sub (a, j) - Array.sub (b, j) in lp (j + 1, acc + diff * diff) end
            in lp (0, 0.0) end
          (* Deterministic k-means++ initialization *)
          val rng = ref (Random.fromSeed seed)
          val centers = Array.tabulate (k, fn _ => Array.array (d, 0.0))
          val () =
            let
              val (c0, g') = Random.int (0, n0 - 1) (!rng)
              val () = rng := g'
              val p0 = Array.sub (pts, c0)
              fun cp j = if j >= d then () else (Array.update (Array.sub (centers, 0), j, Array.sub (p0, j)); cp (j + 1))
            in cp 0 end
          val minD2 = Array.tabulate (n0, fn i => sqDist (Array.sub (pts, i), Array.sub (centers, 0)))
          fun initKMeans c =
            if c >= k then ()
            else
              let
                val sumD = Array.foldl op+ 0.0 minD2
                val chosen =
                  if sumD <= 1.0e~30 then c mod n0
                  else
                    let
                      val (u, g') = Random.real (!rng)
                      val () = rng := g'
                      val target = u * sumD
                      fun scan (i, acc) =
                        if i >= n0 - 1 then i
                        else
                          let val acc' = acc + Array.sub (minD2, i)
                          in if acc' >= target then i else scan (i + 1, acc') end
                    in scan (0, 0.0) end
                val pc = Array.sub (pts, chosen)
                val cc = Array.sub (centers, c)
                fun cp j = if j >= d then () else (Array.update (cc, j, Array.sub (pc, j)); cp (j + 1))
                val () = cp 0
                fun upd i =
                  if i >= n0 then ()
                  else
                    let val ds = sqDist (Array.sub (pts, i), cc)
                    in if ds < Array.sub (minD2, i) then Array.update (minD2, i, ds) else (); upd (i + 1) end
              in
                upd 0;
                initKMeans (c + 1)
              end
          val () = initKMeans 1

          (* Lloyd iterations *)
          val assign = Array.array (n0, 0)
          val counts = Array.array (k, 0)
          val sums = Array.tabulate (k, fn _ => Array.array (d, 0.0))
          fun lloyd iter =
            if iter >= 100 then ()
            else
              let
                val changed = ref false
                fun clr c =
                  if c >= k then ()
                  else
                    (Array.update (counts, c, 0);
                     let val sc = Array.sub (sums, c)
                         fun z j = if j >= d then () else (Array.update (sc, j, 0.0); z (j + 1))
                     in z 0 end;
                     clr (c + 1))
                val () = clr 0
                fun assignPts i =
                  if i >= n0 then ()
                  else
                    let
                      val pi = Array.sub (pts, i)
                      fun best (c, bc, bd) =
                        if c >= k then bc
                        else
                          let val ds = sqDist (pi, Array.sub (centers, c))
                          in if ds < bd then best (c + 1, c, ds) else best (c + 1, bc, bd) end
                      val cNew = best (1, 0, sqDist (pi, Array.sub (centers, 0)))
                      val sc = Array.sub (sums, cNew)
                      fun add j = if j >= d then () else (Array.update (sc, j, Array.sub (sc, j) + Array.sub (pi, j)); add (j + 1))
                    in
                      if cNew <> Array.sub (assign, i) then
                        (Array.update (assign, i, cNew); changed := true)
                      else ();
                      Array.update (counts, cNew, Array.sub (counts, cNew) + 1);
                      add 0;
                      assignPts (i + 1)
                    end
                val () = assignPts 0
                fun updCenters c =
                  if c >= k then ()
                  else
                    let val cnt = Array.sub (counts, c)
                    in
                      if cnt > 0 then
                        let
                          val rCnt = Real.fromInt cnt
                          val cc = Array.sub (centers, c)
                          val sc = Array.sub (sums, c)
                          fun dv j = if j >= d then () else (Array.update (cc, j, Array.sub (sc, j) / rCnt); dv (j + 1))
                        in dv 0 end
                      else ();
                      updCenters (c + 1)
                    end
                val () = updCenters 0
              in
                if !changed then lloyd (iter + 1) else ()
              end
          val () = lloyd 0

          val commArr = Array.array (nOrig, ~1)
          val () =
            let fun wr i = if i >= n0 then () else (Array.update (commArr, Array.sub (denseToOrig, i), Array.sub (assign, i)); wr (i + 1))
            in wr 0 end
        in
          buildPartitionResult (vw, weighted, 1.0, commArr, GraphHierarchy.flat n0)
        end
    end

  (* ---- k-Core & k-Truss ---- *)

  fun kCore (vw : GraphCsr.view) =
    let
      val cVec = GraphCentrality.coreness vw
      val n = Vector.length cVec
      val maxCore = Vector.foldl Int.max 0 cVec
      val shellBuf = Array.array (maxCore + 1, [] : node_id list)
      fun scan u =
        if u >= n then ()
        else
          let val c = Vector.sub (cVec, u)
          in
            if c >= 0 then Array.update (shellBuf, c, u :: Array.sub (shellBuf, c)) else ();
            scan (u + 1)
          end
      val () = scan 0
      val shells = Vector.tabulate (maxCore + 1, fn c => List.rev (Array.sub (shellBuf, c)))
    in
      {coreness = cVec, maxCore = maxCore, shells = shells}
    end

  fun kTruss (vw : GraphCsr.view) =
    let
      val n = GraphCsr.viewNodeCount vw
      val mOrig = GraphCsr.viewEdgeCount vw
      val (active, _, denseToOrig, nAct) = activeInfo vw
      val edgeTrussArr = Array.array (mOrig, 0)
      val nodeTrussArr = Array.array (n, ~1)
      val () =
        let fun initN i = if i >= nAct then () else (Array.update (nodeTrussArr, Array.sub (denseToOrig, i), 0); initN (i + 1))
        in initN 0 end
    in
      if nAct = 0 then
        {edgeTruss = Array.vector edgeTrussArr, nodeTruss = Array.vector nodeTrussArr, maxTruss = 0}
      else
        let
          (* Collect simple undirected edges and map original visible edges to simple edge IDs *)
          val simpPairs = ref ([] : (int * int * int) list) (* u, v, origE *)
          fun scanE e =
            if e >= mOrig then ()
            else
              (if GraphCsr.viewHasEdge (vw, e) then
                 let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                 in
                   if u <> v andalso Array.sub (active, u) andalso Array.sub (active, v) then
                     let val (a, b) = if u < v then (u, v) else (v, u)
                     in simpPairs := (a, b, e) :: !simpPairs end
                   else ()
                 end
               else ();
               scanE (e + 1))
          val () = scanE 0
          fun cmpE ((a1, b1, _), (a2, b2, _)) =
            case Int.compare (a1, a2) of
              EQUAL => Int.compare (b1, b2)
            | ord => ord
          val sortedE = ListSort.sort cmpE (!simpPairs)
          val origToSimp = Array.array (mOrig, ~1)
          val simpEndpoints = DynArray.new (16, (0, 0))
          fun buildSimp ([], prevA, prevB, prevId) = ()
            | buildSimp ((a, b, origE) :: tl, prevA, prevB, prevId) =
                if a = prevA andalso b = prevB then
                  (Array.update (origToSimp, origE, prevId);
                   buildSimp (tl, prevA, prevB, prevId))
                else
                  let val id = DynArray.length simpEndpoints
                  in
                    DynArray.push (simpEndpoints, (a, b));
                    Array.update (origToSimp, origE, id);
                    buildSimp (tl, a, b, id)
                  end
          val () = buildSimp (sortedE, ~1, ~1, ~1)
          val mSimp = DynArray.length simpEndpoints
        in
          if mSimp = 0 then
            {edgeTruss = Array.vector edgeTrussArr, nodeTruss = Array.vector nodeTrussArr, maxTruss = 0}
          else
            let
              val sU = Array.tabulate (mSimp, fn e => #1 (DynArray.sub (simpEndpoints, e)))
              val sV = Array.tabulate (mSimp, fn e => #2 (DynArray.sub (simpEndpoints, e)))
              val deg = Array.array (n, 0)
              val () =
                let fun cnt e = if e >= mSimp then () else
                      let val u = Array.sub (sU, e) val v = Array.sub (sV, e)
                      in Array.update (deg, u, Array.sub (deg, u) + 1);
                         Array.update (deg, v, Array.sub (deg, v) + 1);
                         cnt (e + 1) end
                in cnt 0 end
              val adjBuf = Array.array (n, [] : (int * int) list)
              val () =
                let fun fill e = if e >= mSimp then () else
                      let val u = Array.sub (sU, e) val v = Array.sub (sV, e)
                      in Array.update (adjBuf, u, (v, e) :: Array.sub (adjBuf, u));
                         Array.update (adjBuf, v, (u, e) :: Array.sub (adjBuf, v));
                         fill (e + 1) end
                in fill 0 end
              (* Sort each adjacency list by neighbor id for O(log deg) lookup *)
              val adjSorted = Array.tabulate (n, fn u =>
                Vector.fromList (ListSort.sort (fn ((a, _), (b, _)) => Int.compare (a, b)) (Array.sub (adjBuf, u))))
              fun findEdge (u, target) : int option =
                let
                  val vec = Array.sub (adjSorted, u)
                  fun bs (lo, hi) =
                    if lo > hi then NONE
                    else
                      let
                        val mid = (lo + hi) div 2
                        val (nbr, eid) = Vector.sub (vec, mid)
                      in
                        if nbr = target then SOME eid
                        else if nbr < target then bs (mid + 1, hi)
                        else bs (lo, mid - 1)
                      end
                in bs (0, Vector.length vec - 1) end

              (* Chiba-Nishizeki initial triangle support per simple edge *)
              val sup = Array.array (mSimp, 0)
              val dagAdj = Array.array (n, [] : (int * int) list)
              fun ltDeg (u, v) =
                let val du = Array.sub (deg, u) val dv = Array.sub (deg, v)
                in du < dv orelse (du = dv andalso u < v) end
              val () =
                let fun orient e = if e >= mSimp then () else
                      let val u = Array.sub (sU, e) val v = Array.sub (sV, e)
                      in
                        if ltDeg (u, v) then Array.update (dagAdj, u, (v, e) :: Array.sub (dagAdj, u))
                        else Array.update (dagAdj, v, (u, e) :: Array.sub (dagAdj, v));
                        orient (e + 1)
                      end
                in orient 0 end
              val markNbr = Array.array (n, ~1)
              val markEdge = Array.array (n, ~1)
              val maxSup = ref 0
              val () =
                let
                  fun countTri i =
                    if i >= nAct then ()
                    else
                      let
                        val u = Array.sub (denseToOrig, i)
                        val outU = Array.sub (dagAdj, u)
                        val () = List.app (fn (v, euv) =>
                          (Array.update (markNbr, v, u);
                           Array.update (markEdge, v, euv))) outU
                        val () = List.app (fn (v, euv) =>
                          List.app (fn (w, evw) =>
                            if Array.sub (markNbr, w) = u then
                              let val euw = Array.sub (markEdge, w)
                              in
                                Array.update (sup, euv, Array.sub (sup, euv) + 1);
                                Array.update (sup, evw, Array.sub (sup, evw) + 1);
                                Array.update (sup, euw, Array.sub (sup, euw) + 1)
                              end
                            else ()) (Array.sub (dagAdj, v))) outU
                      in
                        countTri (i + 1)
                      end
                in countTri 0 end
              val () =
                let fun findMax e = if e >= mSimp then () else
                      (if Array.sub (sup, e) > !maxSup then maxSup := Array.sub (sup, e) else (); findMax (e + 1))
                in findMax 0 end

              (* Bucket sort peeling over simple edges *)
              val ms = !maxSup
              val bin = Array.array (ms + 1, 0)
              val () = let fun c e = if e >= mSimp then () else
                             let val s = Array.sub (sup, e)
                             in Array.update (bin, s, Array.sub (bin, s) + 1); c (e + 1) end
                       in c 0 end
              val () = let fun p (s, st) = if s > ms then () else
                             let val cnt = Array.sub (bin, s)
                             in Array.update (bin, s, st); p (s + 1, st + cnt) end
                       in p (0, 0) end
              val edgeOrder = Array.array (mSimp, 0)
              val edgePos = Array.array (mSimp, 0)
              val () = let fun pl e = if e >= mSimp then () else
                             let val s = Array.sub (sup, e) val ps = Array.sub (bin, s)
                             in Array.update (edgePos, e, ps);
                                Array.update (edgeOrder, ps, e);
                                Array.update (bin, s, ps + 1);
                                pl (e + 1) end
                       in pl 0 end
              val () = let fun rst s = if s <= 0 then Array.update (bin, 0, 0)
                             else (Array.update (bin, s, Array.sub (bin, s - 1)); rst (s - 1))
                       in rst ms end

              val removed = Array.array (mSimp, false)
              val simpTruss = Array.array (mSimp, 2)
              fun decSupport (eid, curSup) =
                let
                  val s = Array.sub (sup, eid)
                in
                  if s > curSup then
                    let
                      val pe = Array.sub (edgePos, eid)
                      val pw = Array.sub (bin, s)
                      val w = Array.sub (edgeOrder, pw)
                    in
                      if eid <> w then
                        (Array.update (edgePos, eid, pw);
                         Array.update (edgePos, w, pe);
                         Array.update (edgeOrder, pe, w);
                         Array.update (edgeOrder, pw, eid))
                      else ();
                      Array.update (bin, s, pw + 1);
                      Array.update (sup, eid, s - 1)
                    end
                  else ()
                end

              val maxT = ref 2
              fun peel i =
                if i >= mSimp then ()
                else
                  let
                    val e = Array.sub (edgeOrder, i)
                    val se = Array.sub (sup, e)
                    val tVal = se + 2
                    val () = if tVal > !maxT then maxT := tVal else ()
                    val () = Array.update (simpTruss, e, tVal)
                    val u0 = Array.sub (sU, e)
                    val v0 = Array.sub (sV, e)
                    val (u, v) = if Array.sub (deg, u0) <= Array.sub (deg, v0) then (u0, v0) else (v0, u0)
                    val vecU = Array.sub (adjSorted, u)
                    val lenU = Vector.length vecU
                    fun scanW idx =
                      if idx >= lenU then ()
                      else
                        let val (w, euw) = Vector.sub (vecU, idx)
                        in
                          if not (Array.sub (removed, euw)) then
                            case findEdge (v, w) of
                              SOME evw =>
                                if not (Array.sub (removed, evw)) then
                                  (decSupport (euw, se);
                                   decSupport (evw, se))
                                else ()
                            | NONE => ()
                          else ();
                          scanW (idx + 1)
                        end
                  in
                    scanW 0;
                    Array.update (removed, e, true);
                    peel (i + 1)
                  end
              val () = peel 0

              val () =
                let
                  fun mapBack e =
                    if e >= mOrig then ()
                    else
                      let val sid = Array.sub (origToSimp, e)
                      in
                        if sid >= 0 then
                          let
                            val tv = Array.sub (simpTruss, sid)
                            val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                          in
                            Array.update (edgeTrussArr, e, tv);
                            if tv > Array.sub (nodeTrussArr, u) then Array.update (nodeTrussArr, u, tv) else ();
                            if tv > Array.sub (nodeTrussArr, v) then Array.update (nodeTrussArr, v, tv) else ()
                          end
                        else ();
                        mapBack (e + 1)
                      end
                in mapBack 0 end
            in
              {
                edgeTruss = Array.vector edgeTrussArr,
                nodeTruss = Array.vector nodeTrussArr,
                maxTruss = !maxT
              }
            end
        end
    end

  (* ---- Triangles & Clustering Coefficient (Chiba-Nishizeki) ---- *)

  fun triangles (vw : GraphCsr.view) : {total : int, perNode : int vector} =
    let
      val n = GraphCsr.viewNodeCount vw
      val (_, denseToOrig, nAct, adj, deg, _) = buildSimpleUndir vw
      val perNode = Array.array (n, 0)
    in
      if nAct < 3 then {total = 0, perNode = Array.vector perNode}
      else
        let
          fun ltDeg (u, v) =
            let val du = Vector.sub (deg, u) val dv = Vector.sub (deg, v)
            in du < dv orelse (du = dv andalso u < v) end
          val dag = Array.array (n, [] : int list)
          fun buildDag i =
            if i >= nAct then ()
            else
              let
                val u = Array.sub (denseToOrig, i)
                val nbrs = Vector.sub (adj, u)
                val outRev = ref ([] : int list)
                val () = Vector.app (fn v =>
                  if ltDeg (u, v) then outRev := v :: !outRev else ()) nbrs
              in
                Array.update (dag, u, !outRev);
                buildDag (i + 1)
              end
          val () = buildDag 0
          val mark = Array.array (n, ~1)
          val total = ref 0
          fun count i =
            if i >= nAct then ()
            else
              let
                val u = Array.sub (denseToOrig, i)
                val outU = Array.sub (dag, u)
                val () = List.app (fn v => Array.update (mark, v, u)) outU
                val () = List.app (fn v =>
                  List.app (fn w =>
                    if Array.sub (mark, w) = u then
                      (total := !total + 1;
                       Array.update (perNode, u, Array.sub (perNode, u) + 1);
                       Array.update (perNode, v, Array.sub (perNode, v) + 1);
                       Array.update (perNode, w, Array.sub (perNode, w) + 1))
                    else ()) (Array.sub (dag, v))) outU
              in
                count (i + 1)
              end
          val () = count 0
        in
          {total = !total, perNode = Array.vector perNode}
        end
    end

  fun clusteringCoeff (vw : GraphCsr.view) =
    let
      val n = GraphCsr.viewNodeCount vw
      val (active, denseToOrig, nAct, _, deg, _) = buildSimpleUndir vw
      val {total, perNode} = triangles vw
      val localArr = Array.array (n, 0.0)
      val sumLocal = ref 0.0
      val totalWedges = ref 0
      fun calc i =
        if i >= nAct then ()
        else
          let
            val u = Array.sub (denseToOrig, i)
            val d = Vector.sub (deg, u)
          in
            if d >= 2 then
              let
                val wedges = d * (d - 1) div 2
                val tri = Vector.sub (perNode, u)
                val lc = Real.fromInt tri / Real.fromInt wedges
              in
                totalWedges := !totalWedges + wedges;
                Array.update (localArr, u, lc);
                sumLocal := !sumLocal + lc
              end
            else ();
            calc (i + 1)
          end
      val () = calc 0
      val avg = if nAct = 0 then 0.0 else !sumLocal / Real.fromInt nAct
      val trans = if !totalWedges = 0 then 0.0 else 3.0 * Real.fromInt total / Real.fromInt (!totalWedges)
    in
      {localCoeff = Array.vector localArr, average = avg, transitivity = trans}
    end

  (* ---- Assortativity, Reciprocity, Rich-Club ---- *)

  fun assortativity {weighted : bool} (vw : GraphCsr.view) : real =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val dir = GraphCsr.viewDirection vw
      val isUndir = (dir = GraphCsr.Undirected)
      val outDeg = Array.array (n, 0.0)
      val inDeg = Array.array (n, 0.0)
      val () =
        let
          fun degScan e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (vw, e) then
                 let
                   val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                   val w = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
                   val isD = (not isUndir) andalso GraphCsr.viewEdgeDirected (vw, e)
                 in
                   checkNonNegWeight w;
                   if not isD then
                     (Array.update (outDeg, u, Array.sub (outDeg, u) + w);
                      Array.update (inDeg, u, Array.sub (inDeg, u) + w);
                      if u <> v then
                        (Array.update (outDeg, v, Array.sub (outDeg, v) + w);
                         Array.update (inDeg, v, Array.sub (inDeg, v) + w))
                      else ())
                   else
                     (Array.update (outDeg, u, Array.sub (outDeg, u) + w);
                      Array.update (inDeg, v, Array.sub (inDeg, v) + w))
                 end
               else ();
               degScan (e + 1))
        in degScan 0 end
      val sumW = ref 0.0
      val sumXY = ref 0.0
      val sumX = ref 0.0
      val sumY = ref 0.0
      val sumX2 = ref 0.0
      val sumY2 = ref 0.0
      fun addPair (x, y, w) =
        (sumW := !sumW + w;
         sumXY := !sumXY + w * x * y;
         sumX := !sumX + w * x;
         sumY := !sumY + w * y;
         sumX2 := !sumX2 + w * x * x;
         sumY2 := !sumY2 + w * y * y)
      fun edgeScan e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let
               val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
               val w = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
               val isD = (not isUndir) andalso GraphCsr.viewEdgeDirected (vw, e)
             in
               if w > 0.0 then
                 if not isD then
                   (addPair (Array.sub (outDeg, u), Array.sub (inDeg, v), w);
                    if u <> v then addPair (Array.sub (outDeg, v), Array.sub (inDeg, u), w) else ())
                 else
                   addPair (Array.sub (outDeg, u), Array.sub (inDeg, v), w)
               else ()
             end
           else ();
           edgeScan (e + 1))
      val () = edgeScan 0
      val tw = !sumW
    in
      if tw <= 0.0 then 0.0
      else
        let
          val mx = !sumX / tw
          val my = !sumY / tw
          val cov = !sumXY / tw - mx * my
          val vx = Real.max (0.0, !sumX2 / tw - mx * mx)
          val vy = Real.max (0.0, !sumY2 / tw - my * my)
          val denom = Math.sqrt (vx * vy)
        in
          if denom <= 1.0e~15 then 0.0 else cov / denom
        end
    end

  fun reciprocity (vw : GraphCsr.view) : real =
    let
      val m = GraphCsr.viewEdgeCount vw
      val dir = GraphCsr.viewDirection vw
    in
      if dir = GraphCsr.Undirected then
        let
          fun hasNonLoop e =
            if e >= m then false
            else if GraphCsr.viewHasEdge (vw, e) then
              let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
              in if u <> v then true else hasNonLoop (e + 1) end
            else hasNonLoop (e + 1)
        in if hasNonLoop 0 then 1.0 else 0.0 end
      else
        let
          val pairs = ref ([] : (int * int) list)
          fun scan e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (vw, e) then
                 let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                 in
                   if u <> v then
                     if GraphCsr.viewEdgeDirected (vw, e) then
                       pairs := (u, v) :: !pairs
                     else
                       (pairs := (u, v) :: !pairs; pairs := (v, u) :: !pairs)
                   else ()
                 end
               else ();
               scan (e + 1))
          val () = scan 0
          fun cmp ((a1, b1), (a2, b2)) =
            case Int.compare (a1, a2) of
              EQUAL => Int.compare (b1, b2)
            | ord => ord
          val uniqueDirected = ListSort.sortUnique cmp (!pairs)
          val total = length uniqueDirected
        in
          if total = 0 then 0.0
          else
            let
              val arr = Vector.fromList uniqueDirected
              fun exists (u, v) =
                let
                  fun bs (lo, hi) =
                    if lo > hi then false
                    else
                      let
                        val mid = (lo + hi) div 2
                        val p = Vector.sub (arr, mid)
                      in
                        case cmp ((u, v), p) of
                          EQUAL => true
                        | LESS => bs (lo, mid - 1)
                        | GREATER => bs (mid + 1, hi)
                      end
                in bs (0, total - 1) end
              val recip = Vector.foldl (fn ((u, v), acc) =>
                if exists (v, u) then acc + 1 else acc) 0 arr
            in
              Real.fromInt recip / Real.fromInt total
            end
        end
    end

  fun richClub (vw : GraphCsr.view) : (int * real) list =
    let
      val (_, denseToOrig, nAct, _, deg, simpleEdges) = buildSimpleUndir vw
    in
      if nAct < 2 then []
      else
        let
          val degs = Array.tabulate (nAct, fn i => Vector.sub (deg, Array.sub (denseToOrig, i)))
          val uniqDegs = ListSort.sortUnique Int.compare (Array.foldr op:: [] degs)
          val mSimp = Vector.length simpleEdges
          fun evalK ([], acc) = List.rev acc
            | evalK (k :: ks, acc) =
                let
                  val nk = Array.foldl (fn (d, c) => if d > k then c + 1 else c) 0 degs
                in
                  if nk < 2 then List.rev acc
                  else
                    let
                      val ek = Vector.foldl (fn ((u, v), c) =>
                        if Vector.sub (deg, u) > k andalso Vector.sub (deg, v) > k then c + 1 else c)
                        0 simpleEdges
                      val phi = (2.0 * Real.fromInt ek) / (Real.fromInt nk * Real.fromInt (nk - 1))
                    in
                      evalK (ks, (k, phi) :: acc)
                    end
                end
        in
          evalK (uniqDegs, [])
        end
    end

  (* ---- NMI & ARI ---- *)

  fun buildContingency (a : int vector, b : int vector) =
    let
      val n = Vector.length a
      val () =
        if Vector.length b <> n then
          GraphError.fail (GraphError.InvalidArgument, "cluster vectors must have equal length")
        else ()
      val pairsRev = ref ([] : (int * int) list)
      val asRev = ref ([] : int list)
      val bsRev = ref ([] : int list)
      val nEff = ref 0
      fun scan i =
        if i >= n then ()
        else
          let
            val ca = Vector.sub (a, i)
            val cb = Vector.sub (b, i)
          in
            if ca >= 0 andalso cb >= 0 then
              (nEff := !nEff + 1;
               pairsRev := (ca, cb) :: !pairsRev;
               asRev := ca :: !asRev;
               bsRev := cb :: !bsRev)
            else ();
            scan (i + 1)
          end
      val () = scan 0
      fun runCounts1 xs =
        let
          val s = ListSort.sort Int.compare xs
          fun grp ([], acc) = List.rev acc
            | grp (x :: tl, []) = grp (tl, [(x, 1)])
            | grp (x :: tl, (x0, c) :: acc) =
                if x = x0 then grp (tl, (x0, c + 1) :: acc)
                else grp (tl, (x, 1) :: (x0, c) :: acc)
        in grp (s, []) end
      val countsA = runCounts1 (!asRev)
      val countsB = runCounts1 (!bsRev)
      val mapA = IntTable.new (Int.max (16, length countsA))
      val mapB = IntTable.new (Int.max (16, length countsB))
      val () = List.app (fn (k, c) => IntTable.insert (mapA, k, c)) countsA
      val () = List.app (fn (k, c) => IntTable.insert (mapB, k, c)) countsB
      fun cmpP ((a1, b1), (a2, b2)) =
        case Int.compare (a1, a2) of
          EQUAL => Int.compare (b1, b2)
        | ord => ord
      val sorted = ListSort.sort cmpP (!pairsRev)
      fun runLen ([], acc) = List.rev acc
        | runLen ((x, y) :: tl, []) = runLen (tl, [(x, y, 1)])
        | runLen ((x, y) :: tl, (x0, y0, c) :: acc) =
            if x = x0 andalso y = y0 then runLen (tl, (x0, y0, c + 1) :: acc)
            else runLen (tl, (x, y, 1) :: (x0, y0, c) :: acc)
      val joint = runLen (sorted, [])
    in
      (!nEff, countsA, countsB, mapA, mapB, joint)
    end

  fun nmi (a : int vector, b : int vector) : real =
    let
      val (nEff, countsA, countsB, mapA, mapB, joint) = buildContingency (a, b)
    in
      if nEff <= 1 then 1.0
      else
        let
          val rn = Real.fromInt nEff
          val ha = List.foldl (fn ((_, c), acc) =>
            let val p = Real.fromInt c / rn
            in acc - p * Math.ln p end) 0.0 countsA
          val hb = List.foldl (fn ((_, c), acc) =>
            let val p = Real.fromInt c / rn
            in acc - p * Math.ln p end) 0.0 countsB
        in
          if ha <= 1.0e~15 andalso hb <= 1.0e~15 then 1.0
          else if ha <= 1.0e~15 orelse hb <= 1.0e~15 then 0.0
          else
            let
              val mi = List.foldl (fn ((ca, cb, nij), acc) =>
                let
                  val na = IntTable.lookup (mapA, ca)
                  val nb = IntTable.lookup (mapB, cb)
                  val pij = Real.fromInt nij / rn
                  val pa = Real.fromInt na / rn
                  val pb = Real.fromInt nb / rn
                in
                  acc + pij * Math.ln (pij / (pa * pb))
                end) 0.0 joint
              val res = (2.0 * mi) / (ha + hb)
            in
              Real.min (1.0, Real.max (0.0, res))
            end
        end
    end

  fun ari (a : int vector, b : int vector) : real =
    let
      val (nEff, countsA, countsB, _, _, joint) = buildContingency (a, b)
    in
      if nEff <= 1 then 1.0
      else
        let
          fun comb2 (x : int) : real =
            let val xi = IntInf.fromInt x
            in Real.fromLargeInt (IntInf.div (IntInf.* (xi, IntInf.- (xi, 1)), 2)) end
          val sumNij = List.foldl (fn ((_, _, nij), acc) => acc + comb2 nij) 0.0 joint
          val sumA = List.foldl (fn ((_, c), acc) => acc + comb2 c) 0.0 countsA
          val sumB = List.foldl (fn ((_, c), acc) => acc + comb2 c) 0.0 countsB
          val totComb = comb2 nEff
          val expected = (sumA * sumB) / totComb
          val maxIdx = 0.5 * (sumA + sumB)
          val denom = maxIdx - expected
        in
          if Real.abs denom <= 1.0e~15 then
            if Real.abs (sumNij - maxIdx) <= 1.0e~15 then 1.0 else 0.0
          else
            (sumNij - expected) / denom
        end
    end

  (* ---- Link Prediction ---- *)

  fun linkPrediction (metric : link_metric) (vw : GraphCsr.view, pairs : (node_id * node_id) list) : real list =
    let
      val n = GraphCsr.viewNodeCount vw
      val () = List.app (fn (u, v) =>
        if u < 0 orelse u >= n orelse v < 0 orelse v >= n then
          GraphError.fail (GraphError.InvalidNode, "linkPrediction: vertex out of range")
        else ()) pairs
    in
      case metric of
        SimRank {decay, maxIter, tol} =>
          let
            val () =
              if not (Real.isFinite decay) orelse decay <= 0.0 orelse decay >= 1.0 then
                GraphError.fail (GraphError.InvalidArgument, "SimRank: decay must be in (0, 1)")
              else if maxIter < 0 orelse not (Real.isFinite tol) orelse tol <= 0.0 then
                GraphError.fail (GraphError.InvalidArgument, "SimRank: invalid maxIter or tol")
              else ()
          in
            if n = 0 then List.map (fn _ => 0.0) pairs
            else if n <= 512 then
              (* Exact iterative dense SimRank matrix *)
              let
                val inNbrs = Array.tabulate (n, fn u =>
                  if not (GraphCsr.viewHasNode (vw, u)) then Vector.fromList []
                  else
                    let
                      val acc = ref ([] : int list)
                      val () = GraphCsr.viewFoldIn (fn (x, _, ()) =>
                        if x <> u then acc := x :: !acc else ()) () (vw, u)
                    in Vector.fromList (ListSort.sortUnique Int.compare (!acc)) end)
                val sCur = Array.tabulate (n * n, fn idx =>
                  let val i = idx div n val j = idx mod n
                  in if i = j andalso GraphCsr.viewHasNode (vw, i) then 1.0 else 0.0 end)
                val sNext = Array.array (n * n, 0.0)
                fun step iter =
                  if iter >= maxIter then ()
                  else
                    let
                      val maxDiff = ref 0.0
                      fun row i =
                        if i >= n then ()
                        else
                          let
                            val ni = Array.sub (inNbrs, i)
                            val li = Vector.length ni
                            fun col j =
                              if j >= n then ()
                              else
                                let
                                  val v =
                                    if i = j then (if GraphCsr.viewHasNode (vw, i) then 1.0 else 0.0)
                                    else if li = 0 then 0.0
                                    else
                                      let
                                        val nj = Array.sub (inNbrs, j)
                                        val lj = Vector.length nj
                                      in
                                        if lj = 0 then 0.0
                                        else
                                          let
                                            val sum = ref 0.0
                                            fun pA a =
                                              if a >= li then ()
                                              else
                                                let
                                                  val ia = Vector.sub (ni, a)
                                                  val base = ia * n
                                                  fun pB b =
                                                    if b >= lj then ()
                                                    else
                                                      (sum := !sum + Array.sub (sCur, base + Vector.sub (nj, b));
                                                       pB (b + 1))
                                                in pB 0; pA (a + 1) end
                                          in
                                            pA 0;
                                            (decay * !sum) / (Real.fromInt li * Real.fromInt lj)
                                          end
                                      end
                                  val oldV = Array.sub (sCur, i * n + j)
                                  val df = Real.abs (v - oldV)
                                in
                                  if df > !maxDiff then maxDiff := df else ();
                                  Array.update (sNext, i * n + j, v);
                                  col (j + 1)
                                end
                          in col 0; row (i + 1) end
                      val () = row 0
                      fun copy idx =
                        if idx >= n * n then ()
                        else (Array.update (sCur, idx, Array.sub (sNext, idx)); copy (idx + 1))
                      val () = copy 0
                    in
                      if !maxDiff < tol then () else step (iter + 1)
                    end
                val () = step 0
              in
                List.map (fn (u, v) => Array.sub (sCur, u * n + v)) pairs
              end
            else
              (* Scalable Monte Carlo random-walk coupling SimRank for large n *)
              let
                val inNbrs = Array.tabulate (n, fn u =>
                  if not (GraphCsr.viewHasNode (vw, u)) then Vector.fromList []
                  else
                    let
                      val acc = ref ([] : int list)
                      val () = GraphCsr.viewFoldIn (fn (x, _, ()) =>
                        if x <> u then acc := x :: !acc else ()) () (vw, u)
                    in Vector.fromList (!acc) end)
                val trials = 200
                fun scorePair (u, v) =
                  if u = v then (if GraphCsr.viewHasNode (vw, u) then 1.0 else 0.0)
                  else
                    let
                      val seed0 = Word64.+ (Word64.* (Word64.fromInt (u + 1), 0wx9E3779B97F4A7C15),
                                            Word64.fromInt (v + 17))
                      fun runTrial (t, acc, rng) =
                        if t >= trials then acc / Real.fromInt trials
                        else
                          let
                            fun walk (x, y, stepIdx, cPow, g) =
                              if stepIdx >= maxIter then (0.0, g)
                              else
                                let
                                  val nx = Array.sub (inNbrs, x)
                                  val ny = Array.sub (inNbrs, y)
                                  val lx = Vector.length nx
                                  val ly = Vector.length ny
                                in
                                  if lx = 0 orelse ly = 0 then (0.0, g)
                                  else
                                    let
                                      val (ix, g1) = Random.int (0, lx - 1) g
                                      val (iy, g2) = Random.int (0, ly - 1) g1
                                      val x' = Vector.sub (nx, ix)
                                      val y' = Vector.sub (ny, iy)
                                      val cPow' = cPow * decay
                                    in
                                      if x' = y' then (cPow', g2)
                                      else walk (x', y', stepIdx + 1, cPow', g2)
                                    end
                                end
                            val (sc, rng') = walk (u, v, 0, 1.0, rng)
                          in
                            runTrial (t + 1, acc + sc, rng')
                          end
                    in
                      runTrial (0, 0.0, Random.fromSeed seed0)
                    end
              in
                List.map scorePair pairs
              end
          end
      | _ =>
          let
            val (_, _, _, adj, deg, _) = buildSimpleUndir vw
            val sortedAdj = Array.tabulate (n, fn u =>
              Vector.fromList (ListSort.sort Int.compare (Vector.foldr op:: [] (Vector.sub (adj, u)))))
            fun commonList (u, v) : int list =
              let
                val au = Array.sub (sortedAdj, u)
                val av = Array.sub (sortedAdj, v)
                val lu = Vector.length au
                val lv = Vector.length av
                fun merge (i, j, acc) =
                  if i >= lu orelse j >= lv then List.rev acc
                  else
                    let val x = Vector.sub (au, i) val y = Vector.sub (av, j)
                    in
                      if x = y then merge (i + 1, j + 1, x :: acc)
                      else if x < y then merge (i + 1, j, acc)
                      else merge (i, j + 1, acc)
                    end
              in merge (0, 0, []) end
            fun eval (u, v) =
              if not (GraphCsr.viewHasNode (vw, u)) orelse not (GraphCsr.viewHasNode (vw, v)) then 0.0
              else
                case metric of
                  CommonNeighbors => Real.fromInt (length (commonList (u, v)))
                | Jaccard =>
                    let
                      val cn = length (commonList (u, v))
                      val du = Vector.sub (deg, u)
                      val dv = Vector.sub (deg, v)
                      val un = du + dv - cn
                    in if un <= 0 then 0.0 else Real.fromInt cn / Real.fromInt un end
                | AdamicAdar =>
                    List.foldl (fn (w, acc) =>
                      let val dw = Vector.sub (deg, w)
                      in if dw > 1 then acc + 1.0 / Math.ln (Real.fromInt dw) else acc end)
                      0.0 (commonList (u, v))
                | ResourceAllocation =>
                    List.foldl (fn (w, acc) =>
                      let val dw = Vector.sub (deg, w)
                      in if dw > 0 then acc + 1.0 / Real.fromInt dw else acc end)
                      0.0 (commonList (u, v))
                | PreferentialAttachment =>
                    Real.fromInt (Vector.sub (deg, u)) * Real.fromInt (Vector.sub (deg, v))
                | SimRank _ => 0.0
          in
            List.map eval pairs
          end
    end

  (* ---- Multilevel Coarsening ---- *)

  fun coarsen (opts : coarsen_options) (vw : GraphCsr.view) : GraphHierarchy.t * GraphCsr.t list =
    let
      val strategy = #strategy opts
      val targetNodes = #targetNodes opts
      val maxLevels = #maxLevels opts
      val minRatio = #minRatio opts
      val weighted = #weighted opts
      val () =
        if targetNodes < 1 orelse maxLevels < 0 orelse not (Real.isFinite minRatio)
           orelse minRatio <= 0.0 orelse minRatio > 1.0 then
          GraphError.fail (GraphError.InvalidArgument, "coarsen: invalid targetNodes, maxLevels, or minRatio")
        else
          case strategy of
            AlgebraicDistance {rounds, omega, ...} =>
              if rounds < 0 orelse not (Real.isFinite omega) orelse omega <= 0.0 orelse omega > 1.0 then
                GraphError.fail (GraphError.InvalidArgument, "coarsen: invalid AlgebraicDistance options")
              else ()
          | _ => ()

      (* Check weights before materializing *)
      val mOrig = GraphCsr.viewEdgeCount vw
      val () =
        if weighted then
          let fun chk e = if e >= mOrig then () else
                (if GraphCsr.viewHasEdge (vw, e) then checkNonNegWeight (GraphCsr.viewEdgeWeight (vw, e)) else ();
                 chk (e + 1))
          in chk 0 end
        else ()

      val base0 = GraphCsr.materialize (GraphCsr.undirectedView vw)
      val n0 = GraphCsr.nodeCount base0
    in
      if n0 = 0 then (GraphHierarchy.empty (), [base0])
      else
        let
          fun collapseParallelToCsr (g : GraphCsr.t, fineToCoarse : int vector, coarseN : int) : GraphCsr.t =
            let
              val m = GraphCsr.edgeCount g
              val pairs = ref ([] : (int * int * real) list)
              fun scan e =
                if e >= m then ()
                else
                  let
                    val (u, v) = GraphCsr.edgeEndpoints (g, e)
                    val cu = Vector.sub (fineToCoarse, u)
                    val cv = Vector.sub (fineToCoarse, v)
                  in
                    if cu <> cv then
                      let
                        val w = if weighted then GraphCsr.edgeWeight (g, e) else 1.0
                        val (a, b) = if cu < cv then (cu, cv) else (cv, cu)
                      in
                        pairs := (a, b, w) :: !pairs
                      end
                    else ();
                    scan (e + 1)
                  end
              val () = scan 0
              fun cmpP ((a1, b1, _), (a2, b2, _)) =
                case Int.compare (a1, a2) of
                  EQUAL => Int.compare (b1, b2)
                | ord => ord
              val sorted = ListSort.sort cmpP (!pairs)
              fun merge ([], acc) = List.rev acc
                | merge ((a, b, w) :: tl, []) = merge (tl, [(a, b, w)])
                | merge ((a, b, w) :: tl, (a0, b0, w0) :: acc) =
                    if a = a0 andalso b = b0 then merge (tl, (a0, b0, w0 + w) :: acc)
                    else merge (tl, (a, b, w) :: (a0, b0, w0) :: acc)
              val merged = merge (sorted, [])
              val es = List.map (fn (a, b, w) =>
                {src = a, dst = b, weight = w, directed = false}) merged
            in
              if weighted then
                GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = coarseN, edges = es}
              else
                GraphCsr.fromEdgesUnweighted {
                  direction = GraphCsr.Undirected,
                  nodeCount = coarseN,
                  edges = List.map (fn (a, b, _) => (a, b)) merged
                }
            end

          fun matchStep (g : GraphCsr.t, nodeMass : int array, rng : Random.gen)
              : int vector * int * int array * Random.gen =
            let
              val n = GraphCsr.nodeCount g
              val matched = Array.array (n, false)
              val partner = Array.tabulate (n, fn i => i)
              val order = Array.tabulate (n, fn i => i)
              val rng1 =
                case strategy of
                  WalshawHu =>
                    (ArraySort.sort (fn (a, b) =>
                       case Int.compare (Array.sub (nodeMass, a), Array.sub (nodeMass, b)) of
                         EQUAL => Int.compare (a, b)
                       | ord => ord) order;
                     rng)
                | _ => shuffleArray (order, n, rng)

              (* For AlgebraicDistance, compute 4-vector relaxed coordinates *)
              val algCoordsOpt =
                case strategy of
                  AlgebraicDistance {rounds, omega, ...} =>
                    let
                      val rK = 4
                      val x = Array.tabulate (n * rK, fn idx =>
                        let val h = Random.hash (Word64.fromInt idx)
                        in Real.fromInt (Word64.toInt (Word64.mod (h, 0w1000))) / 1000.0 - 0.5 end)
                      val xNext = Array.array (n * rK, 0.0)
                      fun doRound r =
                        if r >= rounds then ()
                        else
                          let
                            fun stepU u =
                              if u >= n then ()
                              else
                                let
                                  val {offsets = (lo, hi), dst, edges} = GraphCsr.outNeighbors (g, u)
                                  val sumW = ref 0.0
                                  val acc = Array.array (rK, 0.0)
                                  fun sumNbr k =
                                    if k >= hi then ()
                                    else
                                      let
                                        val v = Vector.sub (dst, k)
                                        val e = Vector.sub (edges, k)
                                        val w = if weighted then GraphCsr.edgeWeight (g, e) else 1.0
                                      in
                                        if v <> u andalso w > 0.0 then
                                          (sumW := !sumW + w;
                                           let fun d j = if j >= rK then () else
                                                 (Array.update (acc, j, Array.sub (acc, j) + w * Array.sub (x, v * rK + j));
                                                  d (j + 1))
                                           in d 0 end)
                                        else ();
                                        sumNbr (k + 1)
                                      end
                                  val () = sumNbr lo
                                  val sw = !sumW
                                in
                                  if sw > 0.0 then
                                    let fun upd j = if j >= rK then () else
                                          (Array.update (xNext, u * rK + j,
                                             (1.0 - omega) * Array.sub (x, u * rK + j) +
                                             omega * (Array.sub (acc, j) / sw));
                                           upd (j + 1))
                                    in upd 0 end
                                  else
                                    let fun upd j = if j >= rK then () else
                                          (Array.update (xNext, u * rK + j, Array.sub (x, u * rK + j)); upd (j + 1))
                                    in upd 0 end;
                                  stepU (u + 1)
                                end
                            val () = stepU 0
                            fun cp i = if i >= n * rK then () else (Array.update (x, i, Array.sub (xNext, i)); cp (i + 1))
                            val () = cp 0
                          in doRound (r + 1) end
                      val () = doRound 0
                    in SOME (x, rK) end
                | _ => NONE

              fun edgeScore (u, v, e) =
                let val w = if weighted then GraphCsr.edgeWeight (g, e) else 1.0
                in
                  case algCoordsOpt of
                    NONE =>
                      (case strategy of
                         WalshawHu =>
                           let val mu = Real.fromInt (Array.sub (nodeMass, u))
                               val mv = Real.fromInt (Array.sub (nodeMass, v))
                           in w / Real.max (1.0, mu * mv) end
                       | _ => w)
                  | SOME (x, rK) =>
                      let
                        fun maxDiff (j, mx) =
                          if j >= rK then mx
                          else
                            let val df = Real.abs (Array.sub (x, u * rK + j) - Array.sub (x, v * rK + j))
                            in maxDiff (j + 1, Real.max (mx, df)) end
                        val d = maxDiff (0, 0.0)
                      in
                        w / (d + 1.0e~6)
                      end
                end

              fun matchLoop idx =
                if idx >= n then ()
                else
                  let val u = Array.sub (order, idx)
                  in
                    if Array.sub (matched, u) then matchLoop (idx + 1)
                    else
                      let
                        val {offsets = (lo, hi), dst, edges} = GraphCsr.outNeighbors (g, u)
                        val bestV = ref ~1
                        val bestSc = ref ~1.0
                        fun scan k =
                          if k >= hi then ()
                          else
                            let
                              val v = Vector.sub (dst, k)
                              val e = Vector.sub (edges, k)
                            in
                              if v <> u andalso not (Array.sub (matched, v)) then
                                let val sc = edgeScore (u, v, e)
                                in if sc > !bestSc then (bestSc := sc; bestV := v) else () end
                              else ();
                              scan (k + 1)
                            end
                        val () = scan lo
                      in
                        if !bestV >= 0 then
                          let val v = !bestV
                          in
                            Array.update (matched, u, true);
                            Array.update (matched, v, true);
                            Array.update (partner, u, v);
                            Array.update (partner, v, u)
                          end
                        else
                          Array.update (matched, u, true);
                        matchLoop (idx + 1)
                      end
                  end
              val () = matchLoop 0

              val cidArr = Array.array (n, ~1)
              val nextC = ref 0
              fun assign u =
                if u >= n then ()
                else if Array.sub (cidArr, u) >= 0 then assign (u + 1)
                else
                  let
                    val p = Array.sub (partner, u)
                    val id = !nextC
                    val () = nextC := id + 1
                  in
                    Array.update (cidArr, u, id);
                    Array.update (cidArr, p, id);
                    assign (u + 1)
                  end
              val () = assign 0
              val coarseN = !nextC
              val nextMass = Array.array (coarseN, 0)
              val () =
                let fun sumM u = if u >= n then () else
                      let val c = Array.sub (cidArr, u)
                      in Array.update (nextMass, c, Array.sub (nextMass, c) + Array.sub (nodeMass, u));
                         sumM (u + 1) end
                in sumM 0 end
            in
              (Array.vector cidArr, coarseN, nextMass, rng1)
            end

          val initSeed =
            case strategy of
              AlgebraicDistance {seed, ...} => seed
            | _ => 0w1

          fun run (lvl, gCur : GraphCsr.t, mass : int array, rng : Random.gen,
                   levelsRev : GraphHierarchy.level list, graphsRev : GraphCsr.t list) =
            let val nCur = GraphCsr.nodeCount gCur
            in
              if lvl >= maxLevels orelse nCur <= targetNodes orelse nCur <= 1 then
                (List.rev levelsRev, List.rev graphsRev)
              else
                let
                  val (f2c, coarseN, nextMass, rng') = matchStep (gCur, mass, rng)
                  val ratio = Real.fromInt coarseN / Real.fromInt nCur
                in
                  if coarseN >= nCur orelse ratio > minRatio then
                    (List.rev levelsRev, List.rev graphsRev)
                  else
                    let
                      val lvlRec = {fineToCoarse = f2c, coarseCount = coarseN}
                      val gNext = collapseParallelToCsr (gCur, f2c, coarseN)
                    in
                      run (lvl + 1, gNext, nextMass, rng', lvlRec :: levelsRev, gNext :: graphsRev)
                    end
                end
            end

          val initMass = Array.array (n0, 1)
          val (levels, graphs) = run (0, base0, initMass, Random.fromSeed initSeed, [], [base0])
          val hier =
            case levels of
              [] => GraphHierarchy.flat n0
            | _ => GraphHierarchy.fromCoarseningChain levels
        in
          (hier, graphs)
        end
    end
end
