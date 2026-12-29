(* General rooted cluster, nesting, coarsening, and dendrogram hierarchies.

   Implements: GRAPH_HIERARCHY *)
structure GraphHierarchy :> GRAPH_HIERARCHY =
struct
  type cluster_id = int
  type node_id = int
  type level = {fineToCoarse : int vector, coarseCount : int}
  type dendrogram_merge = {left : cluster_id, right : cluster_id, height : real}

  type t = {
    cCount : int,
    nCount : int,
    rootId : cluster_id,
    parents : cluster_id option vector,
    childrenVec : cluster_id list vector,
    nodeClusters : cluster_id vector,
    directVec : node_id list vector,
    depths : int vector,
    heights : real vector,
    logC : int,
    upTable : int vector, (* cCount * logC flattened binary-lifting table *)
    storedLevels : level list option
  }

  fun checkCluster (h : t, c : cluster_id) =
    if c < 0 orelse c >= #cCount h then
      GraphError.fail (GraphError.InvalidArgument, "cluster " ^ Int.toString c ^ " out of range")
    else ()

  fun checkNode (h : t, u : node_id) =
    if u < 0 orelse u >= #nCount h then
      GraphError.fail (GraphError.InvalidNode, "node " ^ Int.toString u ^ " out of range")
    else ()

  fun empty () : t =
    {
      cCount = 0,
      nCount = 0,
      rootId = ~1,
      parents = Vector.fromList [],
      childrenVec = Vector.fromList [],
      nodeClusters = Vector.fromList [],
      directVec = Vector.fromList [],
      depths = Vector.fromList [],
      heights = Vector.fromList [],
      logC = 1,
      upTable = Vector.fromList [],
      storedLevels = SOME []
    }

  fun buildValidated (cCount : int,
                      parents : cluster_id option vector,
                      nodeClusters : cluster_id vector,
                      heights : real vector,
                      storedLevels : level list option) : t =
    if cCount = 0 then
      if Vector.length nodeClusters = 0 andalso Vector.length parents = 0 andalso Vector.length heights = 0 then
        empty ()
      else GraphError.fail (GraphError.InvalidArgument, "non-empty vectors with zero clusters")
    else
      let
        val () = GraphLimits.checkNodes (GraphLimits.defaultLimits, cCount)
        val nCount = Vector.length nodeClusters
        val () = GraphLimits.checkNodes (GraphLimits.defaultLimits, nCount)
        val () =
          if Vector.length parents <> cCount orelse Vector.length heights <> cCount then
            GraphError.fail (GraphError.InvalidArgument, "cluster vector length mismatch")
          else ()
        val childBuf = Array.array (cCount, [] : cluster_id list)
        val rootRef = ref ~1
        fun scanClusters c =
          if c >= cCount then ()
          else
            (case Vector.sub (parents, c) of
               NONE =>
                 if !rootRef >= 0 then
                   GraphError.fail (GraphError.InvalidArgument, "multiple root clusters in hierarchy")
                 else rootRef := c
             | SOME p =>
                 if p < 0 orelse p >= cCount then
                   GraphError.fail (GraphError.InvalidArgument, "parent cluster out of range")
                 else if p = c then
                   GraphError.fail (GraphError.InvalidArgument, "self-parent loop in hierarchy")
                 else Array.update (childBuf, p, c :: Array.sub (childBuf, p));
             scanClusters (c + 1))
        val () = scanClusters 0
        val rootId = !rootRef
        val () =
          if rootId < 0 then
            GraphError.fail (GraphError.InvalidArgument, "no root cluster in hierarchy")
          else ()
        (* Iterative BFS from root to compute depths and verify tree connectivity. *)
        val depthsArr = Array.array (cCount, ~1)
        val q = DynArray.new (if cCount < 16 then cCount else 16, 0)
        val () = Array.update (depthsArr, rootId, 0)
        val () = DynArray.push (q, rootId)
        val childrenVec = Array.tabulate (cCount, fn c => List.rev (Array.sub (childBuf, c)))
        fun bfs (head, visited) =
          if head >= DynArray.length q then visited
          else
            let
              val c = DynArray.sub (q, head)
              val dc = Array.sub (depthsArr, c)
              val cs = Array.sub (childrenVec, c)
              val () = List.app (fn ch =>
                if Array.sub (depthsArr, ch) >= 0 then
                  GraphError.fail (GraphError.InvalidArgument, "cycle detected in hierarchy")
                else
                  (Array.update (depthsArr, ch, dc + 1);
                   DynArray.push (q, ch))) cs
            in
              bfs (head + 1, visited + 1)
            end
        val visitedCount = bfs (0, 0)
        val () =
          if visitedCount <> cCount then
            GraphError.fail (GraphError.InvalidArgument, "disconnected cycle or unreachable clusters in hierarchy")
          else ()
        val directBuf = Array.array (cCount, [] : node_id list)
        fun scanNodes u =
          if u >= nCount then ()
          else
            let val c = Vector.sub (nodeClusters, u)
            in
              if c < 0 orelse c >= cCount then
                GraphError.fail (GraphError.InvalidArgument, "node cluster out of range")
              else Array.update (directBuf, c, u :: Array.sub (directBuf, c));
              scanNodes (u + 1)
            end
        val () = scanNodes 0
        val directVec = Vector.tabulate (cCount, fn c => List.rev (Array.sub (directBuf, c)))
        (* Build binary lifting table for O(log C) LCA. *)
        fun calcLog (x, k) = if x <= 1 then (if k < 1 then 1 else k) else calcLog (x div 2, k + 1)
        val logC = calcLog (cCount, 1)
        val upArr = Array.array (cCount * logC, rootId)
        fun initUp c =
          if c >= cCount then ()
          else
            let val p = case Vector.sub (parents, c) of NONE => c | SOME pv => pv
            in Array.update (upArr, c * logC, p); initUp (c + 1) end
        val () = initUp 0
        fun fillLog k =
          if k >= logC then ()
          else
            let
              fun fillC c =
                if c >= cCount then ()
                else
                  let
                    val mid = Array.sub (upArr, c * logC + (k - 1))
                    val anc = Array.sub (upArr, mid * logC + (k - 1))
                  in
                    Array.update (upArr, c * logC + k, anc);
                    fillC (c + 1)
                  end
            in
              fillC 0;
              fillLog (k + 1)
            end
        val () = fillLog 1
      in
        {
          cCount = cCount,
          nCount = nCount,
          rootId = rootId,
          parents = parents,
          childrenVec = Array.vector childrenVec,
          nodeClusters = nodeClusters,
          directVec = directVec,
          depths = Array.vector depthsArr,
          heights = heights,
          logC = logC,
          upTable = Array.vector upArr,
          storedLevels = storedLevels
        }
      end

  fun flat (n : int) : t =
    let
      val () = GraphLimits.checkNodes (GraphLimits.defaultLimits, n)
    in
      buildValidated (1,
        Vector.fromList [NONE],
        Vector.tabulate (n, fn _ => 0),
        Vector.fromList [0.0],
        NONE)
    end

  fun fromParentArray {clusterCount, clusterParents, nodeClusters} : t =
    let
      val () = GraphLimits.checkNodes (GraphLimits.defaultLimits, clusterCount)
      val heights = Vector.tabulate (clusterCount, fn _ => 0.0)
    in
      buildValidated (clusterCount, clusterParents, nodeClusters, heights, NONE)
    end

  fun fromTree {root, children = childFn, nodeCluster = ncFn, clusterCount, nodeCount} : t =
    if clusterCount < 0 orelse nodeCount < 0 then
      GraphError.fail (GraphError.InvalidArgument, "fromTree: negative count")
    else if clusterCount = 0 then
      if nodeCount = 0 then empty ()
      else GraphError.fail (GraphError.InvalidArgument, "fromTree: zero clusters with nodes")
    else if root < 0 orelse root >= clusterCount then
      GraphError.fail (GraphError.InvalidArgument, "fromTree: root out of range")
    else
      let
        val () = GraphLimits.checkNodes (GraphLimits.defaultLimits, clusterCount)
        val () = GraphLimits.checkNodes (GraphLimits.defaultLimits, nodeCount)
        val parentsArr = Array.array (clusterCount, NONE : cluster_id option)
        val seen = Array.array (clusterCount, false)
        val q = DynArray.new (16, 0)
        val () = Array.update (seen, root, true)
        val () = DynArray.push (q, root)
        fun bfs head =
          if head >= DynArray.length q then ()
          else
            let
              val c = DynArray.sub (q, head)
              val cs = childFn c
              val () = List.app (fn ch =>
                if ch < 0 orelse ch >= clusterCount then
                  GraphError.fail (GraphError.InvalidArgument, "fromTree: child out of range")
                else if Array.sub (seen, ch) then
                  GraphError.fail (GraphError.InvalidArgument, "fromTree: cycle or shared child")
                else
                  (Array.update (seen, ch, true);
                   Array.update (parentsArr, ch, SOME c);
                   DynArray.push (q, ch))) cs
            in
              bfs (head + 1)
            end
        val () = bfs 0
        fun checkAll c =
          if c >= clusterCount then ()
          else if not (Array.sub (seen, c)) then
            GraphError.fail (GraphError.InvalidArgument, "fromTree: unreachable cluster " ^ Int.toString c)
          else checkAll (c + 1)
        val () = checkAll 0
        val nodeClusters = Vector.tabulate (nodeCount, ncFn)
        val heights = Vector.tabulate (clusterCount, fn _ => 0.0)
      in
        buildValidated (clusterCount, Array.vector parentsArr, nodeClusters, heights, NONE)
      end

  fun fromCoarseningChain (lvls : level list) : t =
    case lvls of
      [] => empty ()
    | first :: _ =>
        let
          val n = Vector.length (#fineToCoarse first)
          val () = GraphLimits.checkNodes (GraphLimits.defaultLimits, n)
          val maxN = #maxNodes GraphLimits.defaultLimits
          (* Validate every level and compute cluster offsets. *)
          fun validate ([], prevCoarse, totalC) = (prevCoarse, totalC)
            | validate ({fineToCoarse, coarseCount} :: tl, expectedFine, totalC) =
                if coarseCount <= 0 then
                  GraphError.fail (GraphError.InvalidArgument, "coarseCount must be positive")
                else if Vector.length fineToCoarse <> expectedFine then
                  GraphError.fail (GraphError.InvalidArgument, "coarsening level size mismatch")
                else if coarseCount > maxN orelse totalC > maxN - coarseCount then
                  GraphError.fail (GraphError.LimitExceeded, "coarsening chain cluster count exceeds maxNodes")
                else
                  (Vector.app (fn c =>
                     if c < 0 orelse c >= coarseCount then
                       GraphError.fail (GraphError.InvalidArgument, "coarse cluster index out of range")
                     else ()) fineToCoarse;
                   validate (tl, coarseCount, totalC + coarseCount))
          val (topCount, sumClusters) = validate (lvls, n, 0)
          val needExtraRoot = topCount > 1
          val () =
            if needExtraRoot andalso sumClusters >= maxN then
              GraphError.fail (GraphError.LimitExceeded, "coarsening chain root exceeds maxNodes")
            else ()
          val totalClusters = if needExtraRoot then sumClusters + 1 else sumClusters
          val parentsArr = Array.array (totalClusters, NONE : cluster_id option)
          fun assignParents ([], offset) = ()
            | assignParents ([{fineToCoarse = _, coarseCount}], offset) =
                if needExtraRoot then
                  let
                    val rootId = sumClusters
                    fun loop i =
                      if i >= coarseCount then ()
                      else (Array.update (parentsArr, offset + i, SOME rootId); loop (i + 1))
                  in
                    loop 0
                  end
                else ()
            | assignParents ({coarseCount, ...} :: (nextLvl :: tail), offset) =
                let
                  val nextOffset = offset + coarseCount
                  val mapVec = #fineToCoarse nextLvl
                  fun loop i =
                    if i >= coarseCount then ()
                    else
                      (Array.update (parentsArr, offset + i, SOME (nextOffset + Vector.sub (mapVec, i)));
                       loop (i + 1))
                in
                  loop 0;
                  assignParents (nextLvl :: tail, nextOffset)
                end
          val () = assignParents (lvls, 0)
          val heights = Vector.tabulate (totalClusters, fn _ => 0.0)
        in
          buildValidated (totalClusters, Array.vector parentsArr, #fineToCoarse first, heights, SOME lvls)
        end

  fun fromDendrogram {leafCount, merges} : t =
    if leafCount < 0 then
      GraphError.fail (GraphError.InvalidArgument, "fromDendrogram: negative leafCount")
    else if leafCount = 0 then
      (case merges of
         [] => empty ()
       | _ => GraphError.fail (GraphError.InvalidArgument, "fromDendrogram: merges with 0 leaves"))
    else
      let
        val () = GraphLimits.checkNodes (GraphLimits.defaultLimits, leafCount)
        val m = List.length merges
        val () =
          if m <> leafCount - 1 then
            GraphError.fail (GraphError.InvalidArgument, "fromDendrogram: expected leafCount - 1 merges")
          else ()
        val maxN = #maxNodes GraphLimits.defaultLimits
        val () =
          if leafCount > maxN - m then
            GraphError.fail (GraphError.LimitExceeded, "fromDendrogram: cluster count exceeds maxNodes")
          else ()
        val cCount = leafCount + m
        val parentsArr = Array.array (cCount, NONE : cluster_id option)
        val heightsArr = Array.array (cCount, 0.0)
        val hasParent = Array.array (cCount, false)
        fun process (idx, []) = ()
          | process (idx, {left, right, height} :: rest) =
              let
                val cid = leafCount + idx
              in
                if not (Real.isFinite height) then
                  GraphError.fail (GraphError.InvalidArgument, "non-finite dendrogram height")
                else if left < 0 orelse left >= cid orelse right < 0 orelse right >= cid orelse left = right then
                  GraphError.fail (GraphError.InvalidArgument, "invalid dendrogram merge children")
                else if Array.sub (hasParent, left) orelse Array.sub (hasParent, right) then
                  GraphError.fail (GraphError.InvalidArgument, "cluster merged more than once in dendrogram")
                else
                  (Array.update (hasParent, left, true);
                   Array.update (hasParent, right, true);
                   Array.update (parentsArr, left, SOME cid);
                   Array.update (parentsArr, right, SOME cid);
                   Array.update (heightsArr, cid, height);
                   process (idx + 1, rest))
              end
        val () = process (0, merges)
        val nodeClusters = Vector.tabulate (leafCount, fn u => u)
      in
        buildValidated (cCount, Array.vector parentsArr, nodeClusters, Array.vector heightsArr, NONE)
      end

  fun clusterCount (h : t) = #cCount h
  fun nodeCount (h : t) = #nCount h

  fun root (h : t) =
    if #cCount h = 0 then
      GraphError.fail (GraphError.InvalidArgument, "empty hierarchy has no root")
    else #rootId h

  fun parent (h : t, c : cluster_id) =
    (checkCluster (h, c); Vector.sub (#parents h, c))

  fun nodeCluster (h : t, u : node_id) =
    (checkNode (h, u); Vector.sub (#nodeClusters h, u))

  fun children (h : t, c : cluster_id) =
    (checkCluster (h, c); Vector.sub (#childrenVec h, c))

  fun directNodes (h : t, c : cluster_id) =
    (checkCluster (h, c); Vector.sub (#directVec h, c))

  fun depth (h : t, c : cluster_id) =
    (checkCluster (h, c); Vector.sub (#depths h, c))

  fun clusterHeight (h : t, c : cluster_id) =
    (checkCluster (h, c); Vector.sub (#heights h, c))

  fun lift (h : t, c : cluster_id, dist : int) : cluster_id =
    let
      val logC = #logC h
      val up = #upTable h
      fun loop (cur, k, d) =
        if d = 0 orelse k >= logC then cur
        else if d mod 2 = 1 then
          loop (Vector.sub (up, cur * logC + k), k + 1, d div 2)
        else
          loop (cur, k + 1, d div 2)
    in
      loop (c, 0, dist)
    end

  fun lca (h : t, c1 : cluster_id, c2 : cluster_id) : cluster_id =
    let
      val () = checkCluster (h, c1)
      val () = checkCluster (h, c2)
      val d1 = Vector.sub (#depths h, c1)
      val d2 = Vector.sub (#depths h, c2)
      val (u0, v0) =
        if d1 > d2 then (lift (h, c1, d1 - d2), c2)
        else if d2 > d1 then (c1, lift (h, c2, d2 - d1))
        else (c1, c2)
    in
      if u0 = v0 then u0
      else
        let
          val logC = #logC h
          val up = #upTable h
          fun climb (u, v, k) =
            if k < 0 then Vector.sub (up, u * logC)
            else
              let
                val u' = Vector.sub (up, u * logC + k)
                val v' = Vector.sub (up, v * logC + k)
              in
                if u' <> v' then climb (u', v', k - 1)
                else climb (u, v, k - 1)
              end
        in
          climb (u0, v0, logC - 1)
        end
    end

  fun nodeLca (h : t, u : node_id, v : node_id) : cluster_id =
    lca (h, nodeCluster (h, u), nodeCluster (h, v))

  fun leaves (h : t, c : cluster_id) : node_id list =
    let
      val () = checkCluster (h, c)
      val stk = DynArray.new (16, 0)
      val () = DynArray.push (stk, c)
      val out = DynArray.new (16, 0)
      fun drain () =
        case DynArray.pop stk of
          NONE => ()
        | SOME cur =>
            (List.app (fn u => DynArray.push (out, u)) (Vector.sub (#directVec h, cur));
             List.app (fn ch => DynArray.push (stk, ch)) (List.rev (Vector.sub (#childrenVec h, cur)));
             drain ())
    in
      drain ();
      DynArray.toList out
    end

  fun inducedCut (h : t, c : cluster_id, csr : GraphCsr.t) : GraphCsr.edge_id list =
    let
      val () = checkCluster (h, c)
      val nG = GraphCsr.nodeCount csr
      val () =
        if nG < #nCount h then
          GraphError.fail (GraphError.InvalidArgument, "CSR graph has fewer nodes than hierarchy")
        else ()
      val inside = Array.array (nG, false)
      val () = List.app (fn u => Array.update (inside, u, true)) (leaves (h, c))
      val m = GraphCsr.edgeCount csr
      val acc = DynArray.new (16, 0)
      fun loop e =
        if e >= m then ()
        else
          let
            val (u, v) = GraphCsr.edgeEndpoints (csr, e)
          in
            if Array.sub (inside, u) <> Array.sub (inside, v) then
              DynArray.push (acc, e)
            else ();
            loop (e + 1)
          end
    in
      loop 0;
      DynArray.toList acc
    end

  fun coarseningLevels (h : t) : level list =
    case #storedLevels h of
      SOME lvls => lvls
    | NONE =>
        if #cCount h = 0 then []
        else
          let
            val cCount = #cCount h
            val maxD = Vector.foldl Int.max 0 (#depths h)
          in
            if maxD = 0 then [{fineToCoarse = #nodeClusters h, coarseCount = 1}]
            else if #nCount h = 0 then []
            else
              let
                val coarseMap = Array.array (cCount, ~1)
                val touched = DynArray.new (16, 0)
                fun buildFromDepth (d, fineToCluster : int vector, fineCount, acc) =
                  if d < 0 then List.rev acc
                  else
                    let
                      val () = DynArray.clear touched
                      fun mapOf c =
                        let val m = Array.sub (coarseMap, c)
                        in
                          if m >= 0 then m
                          else
                            let val id = DynArray.length touched
                            in
                              Array.update (coarseMap, c, id);
                              DynArray.push (touched, c);
                              id
                            end
                        end
                      val fineToCoarse = Vector.tabulate (fineCount, fn i =>
                        let val cid = Vector.sub (fineToCluster, i)
                        in
                          if Vector.sub (#depths h, cid) > d then
                            (case Vector.sub (#parents h, cid) of
                               SOME p => mapOf p
                             | NONE => mapOf cid)
                          else mapOf cid
                        end)
                      val cNext = DynArray.length touched
                      val coarseToCluster = DynArray.toVector touched
                      fun resetTouched i =
                        if i >= cNext then ()
                        else
                          (Array.update (coarseMap, Vector.sub (coarseToCluster, i), ~1);
                           resetTouched (i + 1))
                      val () = resetTouched 0
                      val lvl = {fineToCoarse = fineToCoarse, coarseCount = cNext}
                    in
                      buildFromDepth (d - 1, coarseToCluster, cNext, lvl :: acc)
                    end
              in
                buildFromDepth (maxD, #nodeClusters h, #nCount h, [])
              end
          end
end
