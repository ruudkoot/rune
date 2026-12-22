(* Boyer-Myrvold O(V) planarity testing, Kuratowski witness extraction,
   combinatorial embedding, maximal planar subgraphs, and crossing planarization.

   Implements: GRAPH_PLANAR *)
structure GraphPlanar :> GRAPH_PLANAR =
struct
  type node_id = GraphCsr.node_id
  type edge_id = GraphCsr.edge_id

  datatype kuratowski_kind =
      K5
    | K33

  datatype planarity_result =
      Planar of GraphEmbed.t
    | NonPlanar of {
        kuratowskiKind : kuratowski_kind,
        edges : (int * int) list
      }

  type maximal_planar_result = {
    planar : GraphCsr.t,
    keptEdges : edge_id list,
    omittedEdges : edge_id list,
    embedding : GraphEmbed.t
  }

  type crossing_node = {
    node : node_id,
    edge1 : edge_id,
    edge2 : edge_id
  }

  type planarize_result = {
    planarGraph : GraphCsr.t,
    embedding : GraphEmbed.t,
    crossings : crossing_node list,
    edgeSegments : edge_id list vector
  }

  (* ---- Simple undirected graph extraction ---- *)

  type simple_graph = {
    n : int,
    numSimple : int,
    su : int array,
    sv : int array,
    sOrigEdge : int array,
    adjPtr : int array,
    adjTo : int array,
    adjEdge : int array,
    visEdges : (int * int * int) vector,
    parMap : int list IntMap.map,
    selfLoops : (int * int) list
  }

  fun extractSimpleFromEdges (n : int, visList : (int * int * int) list) : simple_graph =
    let
      val visVec = Vector.fromList visList
      val numVis = Vector.length visVec
      val degA = Array.array (n, 0)
      val loopAcc = ref []
      val nonLoopCount = ref 0
      fun countPass i =
        if i >= numVis then ()
        else
          let
            val (u, v, _) = Vector.sub (visVec, i)
          in
            if u = v then loopAcc := (u, i) :: !loopAcc
            else
              let val a = Int.min (u, v)
              in
                Array.update (degA, a, Array.sub (degA, a) + 1);
                nonLoopCount := !nonLoopCount + 1
              end;
            countPass (i + 1)
          end
      val () = countPass 0
      val offA = Array.array (n + 1, 0)
      fun prefixPass (u, acc) =
        if u >= n then Array.update (offA, n, acc)
        else
          (Array.update (offA, u, acc);
           prefixPass (u + 1, acc + Array.sub (degA, u)))
      val () = prefixPass (0, 0)
      val totalHalfA = !nonLoopCount
      val flatB = Array.array (totalHalfA, 0)
      val flatVisIdx = Array.array (totalHalfA, 0)
      val curA = Array.array (n, 0)
      fun copyOff u =
        if u >= n then ()
        else (Array.update (curA, u, Array.sub (offA, u)); copyOff (u + 1))
      val () = copyOff 0
      fun fillPass i =
        if i >= numVis then ()
        else
          let
            val (u, v, _) = Vector.sub (visVec, i)
          in
            if u <> v then
              let
                val a = Int.min (u, v)
                val b = Int.max (u, v)
                val pos = Array.sub (curA, a)
              in
                Array.update (curA, a, pos + 1);
                Array.update (flatB, pos, b);
                Array.update (flatVisIdx, pos, i)
              end
            else ();
            fillPass (i + 1)
          end
      val () = fillPass 0
      (* Deduplicate (a, b) with a single stamp array *)
      val seenStamp = Array.array (n, ~1)
      val seenSimple = Array.array (n, ~1)
      val suDyn = DynArray.new (Int.max (8, Int.min (totalHalfA, 3 * n + 8)), 0)
      val svDyn = DynArray.new (Int.max (8, Int.min (totalHalfA, 3 * n + 8)), 0)
      val sOrigDyn = DynArray.new (Int.max (8, Int.min (totalHalfA, 3 * n + 8)), 0)
      val parRef = ref IntMap.empty
      val sDeg = Array.array (n, 0)
      fun dedupNode a =
        if a >= n then ()
        else
          let
            val lo = Array.sub (offA, a)
            val hi = Array.sub (offA, a + 1)
            fun scan j =
              if j >= hi then ()
              else
                let
                  val b = Array.sub (flatB, j)
                  val vIdx = Array.sub (flatVisIdx, j)
                in
                  if Array.sub (seenStamp, b) = a then
                    let
                      val sId = Array.sub (seenSimple, b)
                      val prev = case IntMap.find (!parRef, sId) of SOME l => l | NONE => []
                    in
                      parRef := IntMap.insert (!parRef, sId, vIdx :: prev)
                    end
                  else
                    let
                      val sId = DynArray.length suDyn
                    in
                      Array.update (seenStamp, b, a);
                      Array.update (seenSimple, b, sId);
                      DynArray.push (suDyn, a);
                      DynArray.push (svDyn, b);
                      DynArray.push (sOrigDyn, vIdx);
                      Array.update (sDeg, a, Array.sub (sDeg, a) + 1);
                      Array.update (sDeg, b, Array.sub (sDeg, b) + 1)
                    end;
                  scan (j + 1)
                end
          in
            scan lo;
            dedupNode (a + 1)
          end
      val () = dedupNode 0
      val numSimple = DynArray.length suDyn
      val su = Array.tabulate (numSimple, fn i => DynArray.sub (suDyn, i))
      val sv = Array.tabulate (numSimple, fn i => DynArray.sub (svDyn, i))
      val sOrigEdge = Array.tabulate (numSimple, fn i => DynArray.sub (sOrigDyn, i))
      val adjPtr = Array.array (n + 1, 0)
      fun buildAdjPtr (u, acc) =
        if u >= n then Array.update (adjPtr, n, acc)
        else
          (Array.update (adjPtr, u, acc);
           buildAdjPtr (u + 1, acc + Array.sub (sDeg, u)))
      val () = buildAdjPtr (0, 0)
      val adjCur = Array.array (n, 0)
      fun copyAdjPtr u =
        if u >= n then ()
        else (Array.update (adjCur, u, Array.sub (adjPtr, u)); copyAdjPtr (u + 1))
      val () = copyAdjPtr 0
      val adjTo = Array.array (2 * numSimple, 0)
      val adjEdge = Array.array (2 * numSimple, 0)
      fun fillAdj s =
        if s >= numSimple then ()
        else
          let
            val u = Array.sub (su, s)
            val v = Array.sub (sv, s)
            val pu = Array.sub (adjCur, u)
            val pv = Array.sub (adjCur, v)
          in
            Array.update (adjCur, u, pu + 1);
            Array.update (adjCur, v, pv + 1);
            Array.update (adjTo, pu, v);
            Array.update (adjEdge, pu, s);
            Array.update (adjTo, pv, u);
            Array.update (adjEdge, pv, s);
            fillAdj (s + 1)
          end
      val () = fillAdj 0
    in
      {
        n = n,
        numSimple = numSimple,
        su = su,
        sv = sv,
        sOrigEdge = sOrigEdge,
        adjPtr = adjPtr,
        adjTo = adjTo,
        adjEdge = adjEdge,
        visEdges = visVec,
        parMap = !parRef,
        selfLoops = List.rev (!loopAcc)
      }
    end

  fun extractVisibleEdges (vw : GraphCsr.view) : int * (int * int * int) list =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      fun collect (e, acc) =
        if e >= m then List.rev acc
        else if GraphCsr.viewHasEdge (vw, e) then
          let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
          in collect (e + 1, (u, v, e) :: acc)
          end
        else collect (e + 1, acc)
    in
      (n, collect (0, []))
    end

  (* ---- Kuratowski verification & minimal smoothing ---- *)

  fun verifyKuratowskiOnEdges (n : int, edgePairs : (int * int) list, kind : kuratowski_kind) : bool =
    if n < 5 then false
    else
      let
        (* Check distinct edges (as unordered pairs or multiedge check: Kuratowski subdivisions are simple) *)
        val edgeCount = List.length edgePairs
      in
        if edgeCount < 9 then false
        else
          let
            val okBounds = List.all (fn (u, v) =>
              u >= 0 andalso u < n andalso v >= 0 andalso v < n andalso u <> v) edgePairs
          in
            if not okBounds then false
            else
              let
                (* Build adjacency using IntMap to verify simplicity and smooth degree-2 vertices *)
                val adj = Array.array (n, IntSet.empty)
                val dupFound = ref false
                val () = List.app (fn (u, v) =>
                  if IntSet.member (Array.sub (adj, u), v) then dupFound := true
                  else
                    (Array.update (adj, u, IntSet.add (Array.sub (adj, u), v));
                     Array.update (adj, v, IntSet.add (Array.sub (adj, v), u)))) edgePairs
              in
                if !dupFound then false
                else
                  let
                    val active = Array.tabulate (n, fn u => not (IntSet.isEmpty (Array.sub (adj, u))))
                    val q = DynArray.new (32, 0)
                    fun enqueueDeg2 u =
                      if u >= n then ()
                      else
                        (if Array.sub (active, u) andalso IntSet.size (Array.sub (adj, u)) = 2 then
                           DynArray.push (q, u)
                         else ();
                         enqueueDeg2 (u + 1))
                    val () = enqueueDeg2 0
                    val badSmooth = ref false
                    fun smoothLoop idx =
                      if idx >= DynArray.length q orelse !badSmooth then ()
                      else
                        let val u = DynArray.sub (q, idx)
                        in
                          if Array.sub (active, u) andalso IntSet.size (Array.sub (adj, u)) = 2 then
                            case IntSet.toList (Array.sub (adj, u)) of
                              [a, b] =>
                                if a = b orelse IntSet.member (Array.sub (adj, a), b) then
                                  (* Smoothing created a parallel edge or loop -> not a simple K5/K33 subdivision *)
                                  badSmooth := true
                                else
                                  (Array.update (active, u, false);
                                   Array.update (adj, u, IntSet.empty);
                                   Array.update (adj, a, IntSet.add (IntSet.remove (Array.sub (adj, a), u), b));
                                   Array.update (adj, b, IntSet.add (IntSet.remove (Array.sub (adj, b), u), a));
                                   if IntSet.size (Array.sub (adj, a)) = 2 then DynArray.push (q, a) else ();
                                   if IntSet.size (Array.sub (adj, b)) = 2 then DynArray.push (q, b) else ();
                                   smoothLoop (idx + 1))
                            | _ => smoothLoop (idx + 1)
                          else smoothLoop (idx + 1)
                        end
                    val () = smoothLoop 0
                  in
                    if !badSmooth then false
                    else
                      let
                        fun collectVerts (u, acc) =
                          if u >= n then List.rev acc
                          else if Array.sub (active, u) then collectVerts (u + 1, u :: acc)
                          else collectVerts (u + 1, acc)
                        val verts = collectVerts (0, [])
                        val vCount = List.length verts
                      in
                        case kind of
                          K5 =>
                            vCount = 5
                            andalso List.all (fn u => IntSet.size (Array.sub (adj, u)) = 4) verts
                        | K33 =>
                            if vCount <> 6 then false
                            else if not (List.all (fn u => IntSet.size (Array.sub (adj, u)) = 3) verts) then false
                            else
                              let
                                (* Check 2-colorable (bipartite) with 3 + 3 vertices *)
                                val color = Array.array (n, ~1)
                                val v0 = hd verts
                                val () = Array.update (color, v0, 0)
                                val bfsQ = DynArray.new (6, v0)
                                val () = DynArray.push (bfsQ, v0)
                                fun bfs i =
                                  if i >= DynArray.length bfsQ then true
                                  else
                                    let
                                      val u = DynArray.sub (bfsQ, i)
                                      val cu = Array.sub (color, u)
                                      val nbrs = IntSet.toList (Array.sub (adj, u))
                                      fun checkNbrs [] = true
                                        | checkNbrs (w :: ws) =
                                            let val cw = Array.sub (color, w)
                                            in
                                              if cw = cu then false
                                              else if cw < 0 then
                                                (Array.update (color, w, 1 - cu);
                                                 DynArray.push (bfsQ, w);
                                                 checkNbrs ws)
                                              else checkNbrs ws
                                            end
                                    in
                                      checkNbrs nbrs andalso bfs (i + 1)
                                    end
                                val isBip = bfs 0
                                val c0 = List.length (List.filter (fn u => Array.sub (color, u) = 0) verts)
                                val c1 = List.length (List.filter (fn u => Array.sub (color, u) = 1) verts)
                              in
                                isBip andalso DynArray.length bfsQ = 6 andalso c0 = 3 andalso c1 = 3
                              end
                      end
                  end
              end
          end
      end

  fun verifyKuratowski (vw : GraphCsr.view, witness : {kuratowskiKind : kuratowski_kind, edges : (int * int) list}) : bool =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val wEdges = #edges witness
    in
      if not (verifyKuratowskiOnEdges (n, wEdges, #kuratowskiKind witness)) then false
      else
        let
          (* Check every witness edge exists as a visible edge in vw *)
          val adjVis = Array.array (n, IntSet.empty)
          fun loadVis e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (vw, e) then
                 let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                 in
                   if u <> v then
                     (Array.update (adjVis, u, IntSet.add (Array.sub (adjVis, u), v));
                      Array.update (adjVis, v, IntSet.add (Array.sub (adjVis, v), u)))
                   else ()
                 end
               else ();
               loadVis (e + 1))
          val () = loadVis 0
        in
          List.all (fn (u, v) =>
            u >= 0 andalso u < n andalso v >= 0 andalso v < n
            andalso IntSet.member (Array.sub (adjVis, u), v)) wEdges
        end
    end

  (* ---- Boyer-Myrvold O(V) planarity + embedding + Kuratowski ---- *)

  datatype bm_core_result =
      BmPlanar of int list vector  (* simple dartOrder per vertex 0..n-1 *)
    | BmNonPlanar of {kuratowskiKind : kuratowski_kind, edges : (int * int) list}

  (* Forward mutual-free helper: fast planarity-only test on small edge sets via BM *)
  fun runBoyerMyrvold (sg : simple_graph, wantWitness : bool) : bm_core_result =
    let
      val n = #n sg
      val numSimple = #numSimple sg
      val su = #su sg
      val sv = #sv sg
      val adjPtr = #adjPtr sg
      val adjTo = #adjTo sg
      val adjEdge = #adjEdge sg
    in
      if n <= 0 orelse numSimple = 0 then
        BmPlanar (Vector.tabulate (n, fn _ => []))
      else
        let
          (* Step 1: Iterative DFS numbering, parent, tree edges, back edges, leastAncestor *)
          val dfi = Array.array (n, ~1)
          val vOfDfi = Array.array (n, 0)
          val dfsParent = Array.array (n, ~1)
          val parentEdge = Array.array (n, ~1)
          val leastAncestor = Array.array (n, n)
          val backEdgesFrom = Array.array (n, [])
          val dfsChildren = Array.array (n, [])

          val stkNode = DynArray.new (Int.min (n, 256), 0)
          val stkIdx = DynArray.new (Int.min (n, 256), 0)
          val dfiCounter = ref 0

          fun runDfsStart startU =
            if startU >= n then ()
            else if Array.sub (dfi, startU) >= 0 then runDfsStart (startU + 1)
            else
              let
                val d0 = !dfiCounter
                val () = dfiCounter := d0 + 1
                val () = Array.update (dfi, startU, d0)
                val () = Array.update (vOfDfi, d0, startU)
                val () = Array.update (leastAncestor, startU, d0)
                val () = DynArray.push (stkNode, startU)
                val () = DynArray.push (stkIdx, Array.sub (adjPtr, startU))
                fun dfsLoop () =
                  if DynArray.isEmpty stkNode then ()
                  else
                    let
                      val topIdx = DynArray.length stkNode - 1
                      val u = DynArray.sub (stkNode, topIdx)
                      val pos = DynArray.sub (stkIdx, topIdx)
                      val hi = Array.sub (adjPtr, u + 1)
                    in
                      if pos >= hi then
                        (ignore (DynArray.pop stkNode);
                         ignore (DynArray.pop stkIdx);
                         dfsLoop ())
                      else
                        let
                          val () = DynArray.update (stkIdx, topIdx, pos + 1)
                          val w = Array.sub (adjTo, pos)
                          val se = Array.sub (adjEdge, pos)
                          val dw = Array.sub (dfi, w)
                        in
                          if dw < 0 then
                            let
                              val dNext = !dfiCounter
                            in
                              dfiCounter := dNext + 1;
                              Array.update (dfi, w, dNext);
                              Array.update (vOfDfi, dNext, w);
                              Array.update (dfsParent, w, u);
                              Array.update (parentEdge, w, se);
                              Array.update (leastAncestor, w, dNext);
                              Array.update (dfsChildren, u, w :: Array.sub (dfsChildren, u));
                              DynArray.push (stkNode, w);
                              DynArray.push (stkIdx, Array.sub (adjPtr, w));
                              dfsLoop ()
                            end
                          else if dw < Array.sub (dfi, u) andalso w <> Array.sub (dfsParent, u) then
                            (* Back edge from u (descendant) to w (ancestor) *)
                            (Array.update (backEdgesFrom, w, (u, se) :: Array.sub (backEdgesFrom, w));
                             if dw < Array.sub (leastAncestor, u) then
                               Array.update (leastAncestor, u, dw)
                             else ();
                             dfsLoop ())
                          else dfsLoop ()
                        end
                    end
              in
                dfsLoop ();
                runDfsStart (startU + 1)
              end
          val () = runDfsStart 0

          (* Step 2: Bottom-up lowpoint & O(V) bucket-sorted separated DFS child lists *)
          val lowpoint = Array.tabulate (n, fn u => Array.sub (leastAncestor, u))
          fun computeLowpoint d =
            if d < 0 then ()
            else
              let
                val u = Array.sub (vOfDfi, d)
                val p = Array.sub (dfsParent, u)
              in
                if p >= 0 then
                  let
                    val lu = Array.sub (lowpoint, u)
                    val lp = Array.sub (lowpoint, p)
                  in
                    if lu < lp then Array.update (lowpoint, p, lu) else ()
                  end
                else ();
                computeLowpoint (d - 1)
              end
          val () = computeLowpoint (n - 1)

          val sepHead = Array.array (n, ~1)
          val sepPrev = Array.array (n, ~1)
          val sepNext = Array.array (n, ~1)
          (* Bucket sort all children by lowpoint in descending order so prepend yields ascending *)
          val lpBuckets = Array.array (n + 1, [])
          fun fillBuckets c =
            if c >= n then ()
            else
              (if Array.sub (dfsParent, c) >= 0 then
                 let val lp = Array.sub (lowpoint, c)
                 in Array.update (lpBuckets, lp, c :: Array.sub (lpBuckets, lp))
                 end
               else ();
               fillBuckets (c + 1))
          val () = fillBuckets 0
          fun buildSepLists lp =
            if lp < 0 then ()
            else
              (List.app (fn c =>
                 let
                   val p = Array.sub (dfsParent, c)
                   val oldHead = Array.sub (sepHead, p)
                 in
                   Array.update (sepNext, c, oldHead);
                   Array.update (sepPrev, c, ~1);
                   if oldHead >= 0 then Array.update (sepPrev, oldHead, c) else ();
                   Array.update (sepHead, p, c)
                 end) (Array.sub (lpBuckets, lp));
               buildSepLists (lp - 1))
          val () = buildSepLists n

          fun removeSepChild c =
            let
              val p = Array.sub (dfsParent, c)
              val pv = Array.sub (sepPrev, c)
              val nx = Array.sub (sepNext, c)
            in
              if pv >= 0 then Array.update (sepNext, pv, nx)
              else Array.update (sepHead, p, nx);
              if nx >= 0 then Array.update (sepPrev, nx, pv) else ();
              Array.update (sepPrev, c, ~1);
              Array.update (sepNext, c, ~1)
            end

          (* Step 3: Initialize circular doubly-linked adjacency lists & singleton bicomps *)
          val maxEmbedEdges = Int.min (numSimple, 3 * n + 4)
          val numSentinels = 2 * n
          val maxSlots = numSentinels + 2 * maxEmbedEdges + 4
          val link0 = Array.tabulate (maxSlots, fn i => if i < numSentinels then i else ~1)
          val link1 = Array.tabulate (maxSlots, fn i => if i < numSentinels then i else ~1)
          val arcDartId = Array.array (maxSlots, ~1)
          val arcSimpleId = Array.array (maxSlots, ~1)
          val nextArcPair = ref numSentinels

          val extFace0 = Array.array (numSentinels, ~1)
          val extFace1 = Array.array (numSentinels, ~1)
          val bicompFlipped = Array.array (n, false)

          fun setNeighbor (node, oldNbr, newNbr) =
            if Array.sub (link0, node) = oldNbr then Array.update (link0, node, newNbr)
            else Array.update (link1, node, newNbr)

          fun pushArc (x, side, a) =
            let
              val oldEnd = if side = 0 then Array.sub (link0, x) else Array.sub (link1, x)
            in
              if oldEnd = x then
                (Array.update (link0, x, a);
                 Array.update (link1, x, a);
                 Array.update (link0, a, x);
                 Array.update (link1, a, x))
              else
                (setNeighbor (oldEnd, x, a);
                 Array.update (link0, a, x);
                 Array.update (link1, a, oldEnd);
                 if side = 0 then Array.update (link0, x, a) else Array.update (link1, x, a))
            end

          fun allocEdgePair (se : int, u : int, v : int) : int * int =
            let
              val a0 = !nextArcPair
              val a1 = a0 + 1
            in
              nextArcPair := a0 + 2;
              if Array.sub (su, se) = u then
                (Array.update (arcDartId, a0, 2 * se);
                 Array.update (arcDartId, a1, 2 * se + 1))
              else
                (Array.update (arcDartId, a0, 2 * se + 1);
                 Array.update (arcDartId, a1, 2 * se));
              Array.update (arcSimpleId, a0, se);
              Array.update (arcSimpleId, a1, se);
              (a0, a1)
            end

          fun initBicomps c =
            if c >= n then ()
            else
              let val p = Array.sub (dfsParent, c)
              in
                if p >= 0 then
                  let
                    val r = n + c
                    val se = Array.sub (parentEdge, c)
                    val (aR, aC) = allocEdgePair (se, p, c)
                  in
                    pushArc (r, 0, aR);
                    pushArc (c, 0, aC);
                    Array.update (extFace0, r, c);
                    Array.update (extFace1, r, c);
                    Array.update (extFace0, c, r);
                    Array.update (extFace1, c, r)
                  end
                else ();
                initBicomps (c + 1)
              end
          val () = initBicomps 0

          (* Step 4: Walkup & Walkdown state *)
          val visitedStamp = Array.array (numSentinels, ~1)
          val backEdgeFlag = Array.array (n, ~1)
          val pertInt = Array.array (n, [])
          val pertExt = Array.array (n, [])
          val blocked0 = Array.array (numSentinels, ~1)
          val blocked1 = Array.array (numSentinels, ~1)
          val lastStop : (int * int) option array = Array.array (numSentinels, NONE)
          val mergedRoot = Array.array (numSentinels, false)

          fun isPertinent x =
            if x >= n then false
            else Array.sub (backEdgeFlag, x) >= 0
                 orelse not (null (Array.sub (pertInt, x)))
                 orelse not (null (Array.sub (pertExt, x)))

          fun isExternallyActive (x, curDfi) =
            if x >= n then false
            else
              Array.sub (leastAncestor, x) < curDfi
              orelse
              let val h = Array.sub (sepHead, x)
              in h >= 0 andalso Array.sub (lowpoint, h) < curDfi
              end

          fun spliceRoot (u, uIn, r, rIn, rOut) =
            let
              val c = r - n
              val uEnd = if uIn = 0 then Array.sub (link0, u) else Array.sub (link1, u)
              val rAttach = if rOut = 0 then Array.sub (link0, r) else Array.sub (link1, r)
              val rNewOuter = if rIn = 0 then Array.sub (link0, r) else Array.sub (link1, r)
              val nbrIn = if rIn = 0 then Array.sub (extFace0, r) else Array.sub (extFace1, r)
              val nbrOut = if rOut = 0 then Array.sub (extFace0, r) else Array.sub (extFace1, r)
            in
              setNeighbor (uEnd, u, rAttach);
              setNeighbor (rAttach, r, uEnd);
              setNeighbor (rNewOuter, r, u);
              if uIn = 0 then Array.update (link0, u, rNewOuter)
              else Array.update (link1, u, rNewOuter);
              Array.update (link0, r, r);
              Array.update (link1, r, r);
              if uIn = 0 then Array.update (extFace0, u, nbrIn)
              else Array.update (extFace1, u, nbrIn);
              if Array.sub (extFace0, nbrIn) = r then Array.update (extFace0, nbrIn, u) else ();
              if Array.sub (extFace1, nbrIn) = r then Array.update (extFace1, nbrIn, u) else ();
              if Array.sub (extFace0, nbrOut) = r then Array.update (extFace0, nbrOut, u) else ();
              if Array.sub (extFace1, nbrOut) = r then Array.update (extFace1, nbrOut, u) else ();
              Array.update (mergedRoot, r, true);
              removeSepChild c;
              Array.update (bicompFlipped, c, rIn <> uIn)
            end

          fun removePertRoot (w, r, isInt) =
            if isInt then
              Array.update (pertInt, w, List.filter (fn x => x <> r) (Array.sub (pertInt, w)))
            else
              Array.update (pertExt, w, List.filter (fn x => x <> r) (Array.sub (pertExt, w)))

          fun walkup (v, curDfi) =
            let
              fun doBackEdge (wStart, se) =
                let
                  val () = Array.update (backEdgeFlag, wStart, se)
                  fun step (c0, p0, c1, p1) =
                    if c0 < 0 andalso c1 < 0 then ()
                    else
                      let
                        fun advance (c, p) =
                          if c < 0 then (~1, ~1, false)
                          else if Array.sub (visitedStamp, c) = curDfi then (~1, ~1, false)
                          else
                            let val () = Array.update (visitedStamp, c, curDfi)
                            in
                              if c >= n then
                                let
                                  val child = c - n
                                  val u = Array.sub (dfsParent, child)
                                in
                                  if Array.sub (lowpoint, child) >= curDfi then
                                    Array.update (pertInt, u, c :: Array.sub (pertInt, u))
                                  else
                                    Array.update (pertExt, u, c :: Array.sub (pertExt, u));
                                  (u, ~1, true)
                                end
                              else
                                let
                                  val e0 = Array.sub (extFace0, c)
                                  val e1 = Array.sub (extFace1, c)
                                  val nxt =
                                    if p < 0 then e0
                                    else if e0 = p then e1
                                    else e0
                                in
                                  (nxt, c, false)
                                end
                            end
                        val (nc0, np0, jumped0) = advance (c0, p0)
                      in
                        if jumped0 then
                          if nc0 = v then ()
                          else step (nc0, ~1, nc0, ~1)
                        else
                          let
                            fun advance1 (c, p) =
                              if c < 0 then (~1, ~1, false)
                              else if Array.sub (visitedStamp, c) = curDfi then (~1, ~1, false)
                              else
                                let val () = Array.update (visitedStamp, c, curDfi)
                                in
                                  if c >= n then
                                    let
                                      val child = c - n
                                      val u = Array.sub (dfsParent, child)
                                    in
                                      if Array.sub (lowpoint, child) >= curDfi then
                                        Array.update (pertInt, u, c :: Array.sub (pertInt, u))
                                      else
                                        Array.update (pertExt, u, c :: Array.sub (pertExt, u));
                                      (u, ~1, true)
                                    end
                                  else
                                    let
                                      val e0 = Array.sub (extFace0, c)
                                      val e1 = Array.sub (extFace1, c)
                                      val nxt =
                                        if p < 0 then e1
                                        else if e0 = p then e1
                                        else e0
                                    in
                                      (nxt, c, false)
                                    end
                                end
                            val (nc1, np1, jumped1) = advance1 (c1, p1)
                          in
                            if jumped1 then
                              if nc1 = v then ()
                              else step (nc1, ~1, nc1, ~1)
                            else step (nc0, np0, nc1, np1)
                          end
                      end
                in
                  if Array.sub (visitedStamp, wStart) = curDfi then ()
                  else step (wStart, ~1, wStart, ~1)
                end
            in
              List.app doBackEdge (Array.sub (backEdgesFrom, v))
            end

          fun walkdown (v, curDfi) : int =
            let
              val embeddedCount = ref 0
              val rootsToVisit = Array.sub (pertInt, v) @ Array.sub (pertExt, v)
              val () = Array.update (pertInt, v, [])
              val () = Array.update (pertExt, v, [])

              fun runRoot r =
                let
                  val stop0 = ref ~1
                  val stop1 = ref ~1
                  fun walkDir dir =
                    let
                      val startW = if dir = 0 then Array.sub (extFace0, r) else Array.sub (extFace1, r)
                      fun loop (w, prev, prevOut, mStack) =
                        if w = r orelse w < 0 then ()
                        else
                          let
                            val e0 = Array.sub (extFace0, w)
                            val e1 = Array.sub (extFace1, w)
                            val wIn =
                              if e0 <> e1 then (if e0 = prev then 0 else 1)
                              else 1 - prevOut
                            val wOut = 1 - wIn

                            val (wIn', wOut', prev') =
                              if Array.sub (backEdgeFlag, w) >= 0 then
                                let
                                  val se = Array.sub (backEdgeFlag, w)
                                  val () = Array.update (backEdgeFlag, w, ~1)
                                  val () = List.app (fn (u, uIn, _, rSub, rIn, rOut, isInt) =>
                                    (spliceRoot (u, uIn, rSub, rIn, rOut);
                                     removePertRoot (u, rSub, isInt))) (List.rev mStack)
                                  val (aR, aW) = allocEdgePair (se, v, w)
                                in
                                  pushArc (r, dir, aR);
                                  pushArc (w, wIn, aW);
                                  if dir = 0 then Array.update (extFace0, r, w)
                                  else Array.update (extFace1, r, w);
                                  if wIn = 0 then Array.update (extFace0, w, r)
                                  else Array.update (extFace1, w, r);
                                  embeddedCount := !embeddedCount + 1;
                                  (wIn, 1 - wIn, r)
                                end
                              else (wIn, wOut, prev)

                            val mStack' =
                              if prev' = r andalso Array.sub (backEdgeFlag, w) < 0 andalso prev' <> prev then []
                              else mStack

                            val pi = Array.sub (pertInt, w)
                            val pe = Array.sub (pertExt, w)
                          in
                            if not (null pi) orelse not (null pe) then
                              let
                                val (rSub, isInt) =
                                  if not (null pi) then (hd pi, true) else (hd pe, false)
                                val x0 = Array.sub (extFace0, rSub)
                                val x1 = Array.sub (extFace1, rSub)
                                val b0 = Array.sub (blocked0, rSub) = curDfi
                                val b1 = Array.sub (blocked1, rSub) = curDfi
                              in
                                if b0 andalso b1 then
                                  (if dir = 0 then stop0 := w else stop1 := w)
                                else
                                  let
                                    (* Ping-pong along both outer-face sides of rSub to find whether side 0 or side 1
                                       reaches a pertinent internally-active vertex before any externally active vertex. *)
                                    fun pickBestSide () =
                                      let
                                        fun stepOne (c, p, pOut) =
                                          if c < 0 orelse c = rSub then (~1, ~1, 0, true)
                                          else
                                            let
                                              val e0 = Array.sub (extFace0, c)
                                              val e1 = Array.sub (extFace1, c)
                                              val cIn = if e0 <> e1 then (if e0 = p then 0 else 1) else 1 - pOut
                                              val cOut = 1 - cIn
                                              val nxt = if cOut = 0 then e0 else e1
                                            in
                                              (nxt, c, cOut, false)
                                            end
                                        fun pingPong (c0, p0, o0, done0, extPert0,
                                                      c1, p1, o1, done1, extPert1) =
                                          let
                                            val (c0', p0', o0', d0', ep0') =
                                              if done0 orelse c0 < 0 orelse c0 = rSub then
                                                (c0, p0, o0, true, extPert0)
                                              else
                                                let
                                                  val pert = isPertinent c0
                                                  val ext = isExternallyActive (c0, curDfi)
                                                in
                                                  if pert andalso not ext then
                                                    (c0, p0, o0, false, 2) (* 2 = found internal pertinent! *)
                                                  else if ext then
                                                    (c0, p0, o0, true, if pert then 1 else 0)
                                                  else
                                                    let val (nc, np, no, nd) = stepOne (c0, p0, o0)
                                                    in (nc, np, no, nd, extPert0)
                                                    end
                                                end
                                          in
                                            if ep0' = 2 then 0
                                            else
                                              let
                                                val (c1', p1', o1', d1', ep1') =
                                                  if done1 orelse c1 < 0 orelse c1 = rSub then
                                                    (c1, p1, o1, true, extPert1)
                                                  else
                                                    let
                                                      val pert = isPertinent c1
                                                      val ext = isExternallyActive (c1, curDfi)
                                                    in
                                                      if pert andalso not ext then
                                                        (c1, p1, o1, false, 2)
                                                      else if ext then
                                                        (c1, p1, o1, true, if pert then 1 else 0)
                                                      else
                                                        let val (nc, np, no, nd) = stepOne (c1, p1, o1)
                                                        in (nc, np, no, nd, extPert1)
                                                        end
                                                    end
                                              in
                                                if ep1' = 2 then 1
                                                else if d0' andalso d1' then
                                                  if ep0' >= ep1' then 0 else 1
                                                else pingPong (c0', p0', o0', d0', ep0',
                                                               c1', p1', o1', d1', ep1')
                                              end
                                          end
                                      in
                                        pingPong (x0, rSub, 0, false, 0,
                                                  x1, rSub, 1, false, 0)
                                      end
                                    val rOut =
                                      if b0 then 1
                                      else if b1 then 0
                                      else pickBestSide ()
                                    val rIn = 1 - rOut
                                    val nxtW = if rOut = 0 then x0 else x1
                                  in
                                    loop (nxtW, rSub, rOut,
                                      (w, wIn', wOut', rSub, rIn, rOut, isInt) :: mStack')
                                  end
                              end
                            else if isExternallyActive (w, curDfi) then
                              case mStack' of
                                (wTop, wTopIn, wTopOut, rTop, _, rTopOut, isIntTop) :: rest =>
                                  let
                                    val () =
                                      if rTopOut = 0 then Array.update (blocked0, rTop, curDfi)
                                      else Array.update (blocked1, rTop, curDfi)
                                    val other = 1 - rTopOut
                                    val otherBlocked =
                                      if other = 0 then Array.sub (blocked0, rTop) = curDfi
                                      else Array.sub (blocked1, rTop) = curDfi
                                  in
                                    if not otherBlocked then
                                      let
                                        val nxtW = if other = 0 then Array.sub (extFace0, rTop) else Array.sub (extFace1, rTop)
                                      in
                                        loop (nxtW, rTop, other,
                                          (wTop, wTopIn, wTopOut, rTop, rTopOut, other, isIntTop) :: rest)
                                      end
                                    else
                                      let
                                        val s0 = if Array.sub (extFace0, rTop) = w then w else Array.sub (extFace0, rTop)
                                        val s1 = if Array.sub (extFace1, rTop) = w then w else Array.sub (extFace1, rTop)
                                      in
                                        Array.update (lastStop, rTop, SOME (s0, s1));
                                        if dir = 0 then stop0 := wTop else stop1 := wTop
                                      end
                                  end
                              | [] =>
                                  (if dir = 0 then stop0 := w else stop1 := w)
                            else
                              let
                                val e0' = Array.sub (extFace0, w)
                                val e1' = Array.sub (extFace1, w)
                                val nxtW = if e0' = prev' then e1' else e0'
                              in
                                loop (nxtW, w, wOut', mStack')
                              end
                          end
                    in
                      loop (startW, r, dir, [])
                    end
                  val () = walkDir 0
                  val () = walkDir 1
                in
                  if !stop0 >= 0 andalso !stop1 >= 0 then
                    Array.update (lastStop, r, SOME (!stop0, !stop1))
                  else ()
                end

              val () = List.app runRoot rootsToVisit
            in
              !embeddedCount
            end

          (* ---- Kuratowski extraction helpers ---- *)

          fun findCyclePathAndIsolate (vFail : int, curDfi : int) : {kuratowskiKind : kuratowski_kind, edges : (int * int) list} =
            let
              (* Find an unembedded back edge (vFail, wBack) *)
              val (wBack, seBack) =
                case List.find (fn (w, _) => Array.sub (backEdgeFlag, w) >= 0) (Array.sub (backEdgesFrom, vFail)) of
                  SOME p => p
                | NONE => hd (Array.sub (backEdgesFrom, vFail))

              (* Helper: find stopping bicomp rStop on the ancestor chain from wBack up to vFail *)
              fun findStopBicomp (cur, prevChild) =
                if cur = vFail then
                  let val r = n + prevChild
                  in
                    case Array.sub (lastStop, r) of
                      SOME xy => SOME (r, prevChild, xy)
                    | NONE => NONE
                  end
                else if cur < 0 then NONE
                else
                  let
                    val p = Array.sub (dfsParent, cur)
                    val r = n + cur
                  in
                    if not (Array.sub (mergedRoot, r)) then
                      case Array.sub (lastStop, r) of
                        SOME xy => SOME (r, cur, xy)
                      | NONE => findStopBicomp (p, cur)
                    else findStopBicomp (p, cur)
                  end

              (* Helper: extract external path from externally active x to an ancestor < curDfi *)
              fun externalPathFrom (x : int) : (int * int) list * int =
                let
                  fun pathToMinAnc (u, acc) =
                    if Array.sub (leastAncestor, u) < curDfi then
                      (* Find the actual back edge from u to an ancestor < curDfi *)
                      let
                        val lo = Array.sub (adjPtr, u)
                        val hi = Array.sub (adjPtr, u + 1)
                        fun findAnc idx =
                          if idx >= hi then (~1, ~1)
                          else
                            let val z = Array.sub (adjTo, idx)
                            in
                              if Array.sub (dfi, z) < curDfi andalso z <> Array.sub (dfsParent, u) then
                                (z, Array.sub (dfi, z))
                              else findAnc (idx + 1)
                            end
                        val (anc, ancDfi) = findAnc lo
                      in
                        if anc >= 0 then (List.rev ((u, anc) :: acc), anc)
                        else (List.rev acc, u)
                      end
                    else
                      let val c = Array.sub (sepHead, u)
                      in
                        if c >= 0 andalso Array.sub (lowpoint, c) < curDfi then
                          (* Walk down DFS tree edges through children with lowpoint < curDfi *)
                          let
                            fun pickChild z =
                              if Array.sub (leastAncestor, z) < curDfi then z
                              else
                                let
                                  fun findMinC [] = z
                                    | findMinC (ch :: chs) =
                                        if Array.sub (lowpoint, ch) < curDfi then ch
                                        else findMinC chs
                                in
                                  pickChild (findMinC (Array.sub (dfsChildren, z)))
                                end
                            (* Simpler iterative descent from c *)
                            fun descend (z, dAcc) =
                              if Array.sub (leastAncestor, z) < curDfi then
                                (z, dAcc)
                              else
                                let
                                  fun findCh [] = ~1
                                    | findCh (ch :: chs) =
                                        if Array.sub (lowpoint, ch) < curDfi then ch
                                        else findCh chs
                                  val ch = findCh (Array.sub (dfsChildren, z))
                                in
                                  if ch < 0 then (z, dAcc)
                                  else descend (ch, (z, ch) :: dAcc)
                                end
                            val (zLeaf, dAcc) = descend (c, (u, c) :: acc)
                            val lo = Array.sub (adjPtr, zLeaf)
                            val hi = Array.sub (adjPtr, zLeaf + 1)
                            fun findAnc idx =
                              if idx >= hi then ~1
                              else
                                let val w = Array.sub (adjTo, idx)
                                in
                                  if Array.sub (dfi, w) < curDfi andalso w <> Array.sub (dfsParent, zLeaf) then w
                                  else findAnc (idx + 1)
                                end
                            val anc = findAnc lo
                          in
                            if anc >= 0 then (List.rev ((zLeaf, anc) :: dAcc), anc)
                            else (List.rev dAcc, zLeaf)
                          end
                        else (List.rev acc, u)
                      end
                in
                  pathToMinAnc (x, [])
                end

              (* Helper: collect simple edges of current embedded graph up to failure *)
              fun collectEmbeddedSimpleEdges (maxAllowed : int) : (int * int) list =
                let
                  val kRef = ref numSentinels
                  val lim = !nextArcPair
                  val seenS = Array.array (numSimple, false)
                  val acc = ref []
                in
                  while !kRef < lim do
                    let
                      val se = Array.sub (arcSimpleId, !kRef)
                    in
                      if se >= 0 andalso se < numSimple andalso not (Array.sub (seenS, se)) then
                        (Array.update (seenS, se, true);
                         acc := (Array.sub (su, se), Array.sub (sv, se)) :: !acc)
                      else ();
                      kRef := !kRef + 2
                    end;
                  !acc
                end

              (* Minimize a non-planar edge list down to K5 or K33 via smoothing + chunked deletion *)
              fun extractMinimalWitness (candEdges : (int * int) list) : {kuratowskiKind : kuratowski_kind, edges : (int * int) list} =
                let
                  (* Deduplicate unordered pairs *)
                  val pairSet = Array.array (n, IntSet.empty)
                  val uniqEdges = DynArray.new (64, (0, 0))
                  val () = List.app (fn (u, v) =>
                    if u <> v then
                      let
                        val a = Int.min (u, v)
                        val b = Int.max (u, v)
                      in
                        if not (IntSet.member (Array.sub (pairSet, a), b)) then
                          (Array.update (pairSet, a, IntSet.add (Array.sub (pairSet, a), b));
                           DynArray.push (uniqEdges, (a, b)))
                        else ()
                      end
                    else ()) candEdges

                  fun testEdgeList (es : (int * int) list) : bool =
                    let
                      val sgSub = extractSimpleFromEdges (n, List.map (fn (u, v) => (u, v, 0)) es)
                    in
                      case runBoyerMyrvold (sgSub, false) of
                        BmPlanar _ => true
                      | BmNonPlanar _ => false
                    end

                  (* Chunked deletion: reduce es to minimal non-planar edge set *)
                  fun minimizeEdges (es : (int * int) list) : (int * int) list =
                    let
                      val vec = Vector.fromList es
                      val m = Vector.length vec
                      val keep = Array.array (m, true)
                      fun activeList () =
                        let
                          fun f (i, acc) =
                            if i >= m then List.rev acc
                            else if Array.sub (keep, i) then f (i + 1, Vector.sub (vec, i) :: acc)
                            else f (i + 1, acc)
                        in f (0, []) end
                      fun passChunk chunkSz =
                        if chunkSz < 1 then ()
                        else
                          let
                            fun step pos =
                              if pos >= m then ()
                              else
                                let
                                  val endPos = Int.min (m, pos + chunkSz)
                                  val saved = ref []
                                  fun dropRange i =
                                    if i >= endPos then ()
                                    else
                                      (if Array.sub (keep, i) then
                                         (Array.update (keep, i, false);
                                          saved := i :: !saved)
                                       else ();
                                       dropRange (i + 1))
                                  val () = dropRange pos
                                in
                                  if not (null (!saved)) then
                                    if testEdgeList (activeList ()) then
                                      (* Removing chunk made it planar -> restore! *)
                                      List.app (fn i => Array.update (keep, i, true)) (!saved)
                                    else ()
                                  else ();
                                  step endPos
                                end
                          in
                            step 0;
                            if chunkSz = 1 then ()
                            else passChunk (Int.max (1, chunkSz div 2))
                          end
                      val initChunk = Int.max (1, m div 8)
                    in
                      passChunk initChunk;
                      if initChunk > 1 then passChunk 1 else ();
                      activeList ()
                    end

                  (* Smooth degree-2 vertices of a small non-planar edge set into virtual paths *)
                  fun classifyOrRefine (es : (int * int) list) =
                    if verifyKuratowskiOnEdges (n, es, K5) then
                      {kuratowskiKind = K5, edges = es}
                    else if verifyKuratowskiOnEdges (n, es, K33) then
                      {kuratowskiKind = K33, edges = es}
                    else
                      let
                        val minEs = minimizeEdges es
                      in
                        if verifyKuratowskiOnEdges (n, minEs, K5) then
                          {kuratowskiKind = K5, edges = minEs}
                        else if verifyKuratowskiOnEdges (n, minEs, K33) then
                          {kuratowskiKind = K33, edges = minEs}
                        else
                          (* Smooth degree-2 chains into super-edges, minimize, expand! *)
                          let
                            val adjM = Array.array (n, IntMap.empty)
                            val active = Array.array (n, false)
                            val () = List.app (fn (u, v) =>
                              (Array.update (active, u, true);
                               Array.update (active, v, true);
                               Array.update (adjM, u, IntMap.insert (Array.sub (adjM, u), v, [(u, v)]));
                               Array.update (adjM, v, IntMap.insert (Array.sub (adjM, v), u, [(u, v)])))) minEs
                            val q = DynArray.new (32, 0)
                            fun initQ u =
                              if u >= n then ()
                              else
                                (if Array.sub (active, u) andalso IntMap.size (Array.sub (adjM, u)) = 2 then
                                   DynArray.push (q, u)
                                 else ();
                                 initQ (u + 1))
                            val () = initQ 0
                            fun smooth i =
                              if i >= DynArray.length q then ()
                              else
                                let val u = DynArray.sub (q, i)
                                in
                                  if Array.sub (active, u) andalso IntMap.size (Array.sub (adjM, u)) = 2 then
                                    case IntMap.toList (Array.sub (adjM, u)) of
                                      [(a, pA), (b, pB)] =>
                                        if a = b orelse IntMap.member (Array.sub (adjM, a), b) then
                                          smooth (i + 1)
                                        else
                                          let val combined = pA @ pB
                                          in
                                            Array.update (active, u, false);
                                            Array.update (adjM, u, IntMap.empty);
                                            Array.update (adjM, a,
                                              IntMap.insert (IntMap.remove (Array.sub (adjM, a), u), b, combined));
                                            Array.update (adjM, b,
                                              IntMap.insert (IntMap.remove (Array.sub (adjM, b), u), a, combined));
                                            if IntMap.size (Array.sub (adjM, a)) = 2 then DynArray.push (q, a) else ();
                                            if IntMap.size (Array.sub (adjM, b)) = 2 then DynArray.push (q, b) else ();
                                            smooth (i + 1)
                                          end
                                    | _ => smooth (i + 1)
                                  else smooth (i + 1)
                                end
                            val () = smooth 0
                            val superEdges = DynArray.new (16, (0, 0, []))
                            fun collectSuper u =
                              if u >= n then ()
                              else
                                (if Array.sub (active, u) then
                                   IntMap.appi (fn (v, path) =>
                                     if u < v then DynArray.push (superEdges, (u, v, path))
                                     else ()) (Array.sub (adjM, u))
                                 else ();
                                 collectSuper (u + 1))
                            val () = collectSuper 0
                            val numSE = DynArray.length superEdges
                            val keepSE = Array.array (numSE, true)
                            fun activePairs () =
                              let
                                fun f (i, acc) =
                                  if i >= numSE then acc
                                  else if Array.sub (keepSE, i) then
                                    let val (u, v, _) = DynArray.sub (superEdges, i)
                                    in f (i + 1, (u, v) :: acc)
                                    end
                                  else f (i + 1, acc)
                              in f (0, []) end
                            fun minSuper i =
                              if i >= numSE then ()
                              else
                                (Array.update (keepSE, i, false);
                                 if testEdgeList (activePairs ()) then
                                   Array.update (keepSE, i, true)
                                 else ();
                                 minSuper (i + 1))
                            val () = minSuper 0
                            fun expandSuper (i, acc) =
                              if i >= numSE then acc
                              else if Array.sub (keepSE, i) then
                                let val (_, _, p) = DynArray.sub (superEdges, i)
                                in expandSuper (i + 1, p @ acc)
                                end
                              else expandSuper (i + 1, acc)
                            val finalEs = expandSuper (0, [])
                          in
                            if verifyKuratowskiOnEdges (n, finalEs, K5) then
                              {kuratowskiKind = K5, edges = finalEs}
                            else
                              {kuratowskiKind = K33, edges = finalEs}
                          end
                      end
                in
                  classifyOrRefine (DynArray.toList uniqEdges)
                end

              (* Try fast Boyer-Myrvold local isolation first when bicomp R is available *)
              val fastCandidateOpt =
                case findStopBicomp (wBack, wBack) of
                  NONE => NONE
                | SOME (rStop, cStop, (stopX, stopY)) =>
                    let
                      val uR = Array.sub (dfsParent, cStop)
                      (* Walk outer face of R starting at rStop *)
                      val outerVerts = DynArray.new (32, 0)
                      val outerEdges = DynArray.new (32, (0, 0))
                      val onOuter = Array.array (numSentinels, false)
                      val sideMark = Array.array (n, 0) (* 1 = left, 2 = right *)

                      fun realV x = if x >= n then uR else x

                      fun walkSide (dir, markVal) =
                        let
                          val first = if dir = 0 then Array.sub (extFace0, rStop) else Array.sub (extFace1, rStop)
                          fun loop (cur, prev) =
                            if cur = rStop orelse cur < 0 then ()
                            else
                              (DynArray.push (outerVerts, cur);
                               Array.update (onOuter, cur, true);
                               if cur < n then Array.update (sideMark, cur, markVal) else ();
                               DynArray.push (outerEdges, (realV prev, realV cur));
                               let
                                 val e0 = Array.sub (extFace0, cur)
                                 val e1 = Array.sub (extFace1, cur)
                                 val nxt = if e0 = prev then e1 else e0
                               in
                                 if nxt = rStop then
                                   DynArray.push (outerEdges, (realV cur, realV rStop))
                                 else loop (nxt, cur)
                               end)
                        in
                          loop (first, rStop)
                        end
                      val () = Array.update (onOuter, rStop, true)
                      val () = walkSide (0, 1)
                      (* Note: walking dir=0 all the way around R visits the entire outer cycle! *)
                      (* Split outerVerts into Left (before wPert) and Right (after wPert) *)
                      (* Find wPert: ancestor of wBack that lies on outer face of R *)
                      fun findWPert u =
                        if u < 0 orelse u = uR then ~1
                        else if Array.sub (onOuter, u) then u
                        else findWPert (Array.sub (dfsParent, u))
                      val wPert = findWPert wBack
                    in
                      if wPert < 0 then NONE
                      else
                        let
                          val ovLen = DynArray.length outerVerts
                          val () = Array.update (sideMark, wPert, 0)
                          val seenW = ref false
                          fun markSides i =
                            if i >= ovLen then ()
                            else
                              let val x = DynArray.sub (outerVerts, i)
                              in
                                if x = wPert then seenW := true
                                else if x < n then
                                  Array.update (sideMark, x, if !seenW then 2 else 1)
                                else ();
                                markSides (i + 1)
                              end
                          val () = markSides 0

                          (* Collect BFS X-Y path inside R avoiding rStop and wPert *)
                          fun arcToNeighbor (u, a) =
                            let
                              val se = Array.sub (arcSimpleId, a)
                              val x = Array.sub (su, se)
                              val y = Array.sub (sv, se)
                              val ru = if u >= n then uR else u
                            in
                              if x = ru then y else x
                            end

                          fun collectArcEdges x =
                            let
                              val start = Array.sub (link0, x)
                              fun walk (cur, prev, acc) =
                                if cur = x then acc
                                else
                                  let
                                    val nxt =
                                      if Array.sub (link0, cur) = prev then Array.sub (link1, cur)
                                      else Array.sub (link0, cur)
                                  in
                                    walk (nxt, cur, arcToNeighbor (x, cur) :: acc)
                                  end
                            in
                              if start = x then [] else walk (start, x, [])
                            end

                          val bfsPar = Array.array (n, ~1)
                          val bfsVis = Array.array (n, false)
                          val bfsQ = DynArray.new (32, 0)
                          val () = Array.update (bfsVis, uR, true)
                          val () = Array.update (bfsVis, wPert, true)
                          fun seedLeft i =
                            if i >= ovLen then ()
                            else
                              let val x = DynArray.sub (outerVerts, i)
                              in
                                if x < n andalso Array.sub (sideMark, x) = 1 then
                                  (Array.update (bfsVis, x, true);
                                   DynArray.push (bfsQ, x))
                                else ();
                                seedLeft (i + 1)
                              end
                          val () = seedLeft 0
                          fun bfsXY idx =
                            if idx >= DynArray.length bfsQ then NONE
                            else
                              let
                                val u = DynArray.sub (bfsQ, idx)
                                val nbrs = collectArcEdges u
                                fun scan [] = bfsXY (idx + 1)
                                  | scan (w :: ws) =
                                      if w = uR orelse w = wPert then scan ws
                                      else if Array.sub (sideMark, w) = 2 then
                                        (* Reached right side! Reconstruct path *)
                                        let
                                          fun recPath (cur, acc) =
                                            let val p = Array.sub (bfsPar, cur)
                                            in
                                              if p < 0 then acc
                                              else recPath (p, (p, cur) :: acc)
                                            end
                                        in
                                          SOME (recPath (w, []), (u, w))
                                        end
                                      else if not (Array.sub (bfsVis, w)) then
                                        (Array.update (bfsVis, w, true);
                                         Array.update (bfsPar, w, u);
                                         DynArray.push (bfsQ, w);
                                         scan ws)
                                      else scan ws
                              in
                                scan nbrs
                              end
                          val xyRes = bfsXY 0
                          val xyEdges =
                            case xyRes of
                              SOME (p, (lu, rw)) =>
                                let
                                  fun recP (cur, acc) =
                                    let val pr = Array.sub (bfsPar, cur)
                                    in if pr < 0 then acc else recP (pr, (pr, cur) :: acc)
                                    end
                                in
                                  (lu, rw) :: recP (lu, [])
                                end
                            | NONE => []

                          (* Also find Z-path from wPert to xyPath vertices (for K5 Minor E) *)
                          val xySet = Array.array (n, false)
                          val () = List.app (fn (a, b) =>
                            (Array.update (xySet, a, true);
                             Array.update (xySet, b, true))) xyEdges
                          val zEdges =
                            if null xyEdges then []
                            else
                              let
                                val zPar = Array.array (n, ~1)
                                val zVis = Array.array (n, false)
                                val zQ = DynArray.new (16, 0)
                                val () = Array.update (zVis, uR, true)
                                val () = Array.update (zVis, stopX, true)
                                val () = Array.update (zVis, stopY, true)
                                val () = Array.update (zVis, wPert, true)
                                val () = DynArray.push (zQ, wPert)
                                fun bfsZ idx =
                                  if idx >= DynArray.length zQ then []
                                  else
                                    let
                                      val u = DynArray.sub (zQ, idx)
                                      val nbrs = collectArcEdges u
                                      fun scan [] = bfsZ (idx + 1)
                                        | scan (w :: ws) =
                                            if Array.sub (xySet, w) then
                                              let
                                                fun recZ (cur, acc) =
                                                  let val p = Array.sub (zPar, cur)
                                                  in if p < 0 then acc else recZ (p, (p, cur) :: acc)
                                                  end
                                              in
                                                (u, w) :: recZ (u, [])
                                              end
                                            else if not (Array.sub (zVis, w)) andalso Array.sub (sideMark, w) = 0 then
                                              (Array.update (zVis, w, true);
                                               Array.update (zPar, w, u);
                                               DynArray.push (zQ, w);
                                               scan ws)
                                            else scan ws
                                    in
                                      scan nbrs
                                    end
                              in
                                bfsZ 0
                              end

                          val (pX, ancX) = externalPathFrom stopX
                          val (pY, ancY) = externalPathFrom stopY

                          (* Pertinent path from wPert down to wBack + back edge (wBack, vFail) *)
                          fun treePathDown (cur, target, acc) =
                            if cur = target then acc
                            else
                              let val p = Array.sub (dfsParent, cur)
                              in treePathDown (p, target, (p, cur) :: acc)
                              end
                          val pW = (wBack, vFail) :: treePathDown (wBack, wPert, [])

                          (* Spine path from uR up to min(ancX, ancY, vFail) *)
                          val minAnc =
                            let
                              val d0 = Array.sub (dfi, vFail)
                              val d1 = Array.sub (dfi, ancX)
                              val d2 = Array.sub (dfi, ancY)
                              val md = Int.min (d0, Int.min (d1, d2))
                            in Array.sub (vOfDfi, md)
                            end
                          val spine = treePathDown (uR, minAnc, [])
                          val extraR =
                            if uR <> vFail then #1 (externalPathFrom uR) else []
                          val combined =
                            DynArray.toList outerEdges @ xyEdges @ zEdges @ pX @ pY @ pW @ spine @ extraR
                          val sgCand = extractSimpleFromEdges (n, List.map (fn (u, v) => (u, v, 0)) combined)
                        in
                          case runBoyerMyrvold (sgCand, false) of
                            BmPlanar _ => NONE
                          | BmNonPlanar _ => SOME combined
                        end
                    end
            in
              case fastCandidateOpt of
                SOME cand => extractMinimalWitness cand
              | NONE =>
                  (* Fallback: embedded edges + unembedded edges of current component up to vFail *)
                  let
                    val embEdges = collectEmbeddedSimpleEdges (3 * n + 4)
                    val allSub = (wBack, vFail) :: embEdges
                    val sgCand = extractSimpleFromEdges (n, List.map (fn (u, v) => (u, v, 0)) allSub)
                  in
                    case runBoyerMyrvold (sgCand, false) of
                      BmNonPlanar _ => extractMinimalWitness allSub
                    | BmPlanar _ =>
                        (* Full simple edge set of the graph *)
                        let
                          val fullEs = List.tabulate (numSimple, fn s => (Array.sub (su, s), Array.sub (sv, s)))
                        in
                          extractMinimalWitness fullEs
                        end
                  end
            end

          (* Step 5: Main reverse-DFI loop *)
          fun mainLoop d =
            if d < 0 then NONE
            else
              let
                val v = Array.sub (vOfDfi, d)
                val expected = List.length (Array.sub (backEdgesFrom, v))
              in
                if expected > 0 then
                  let
                    val () = walkup (v, d)
                    val emb = walkdown (v, d)
                  in
                    if emb < expected then SOME (v, d)
                    else mainLoop (d - 1)
                  end
                else mainLoop (d - 1)
              end
        in
          case mainLoop (n - 1) of
            SOME (vFail, curDfi) =>
              if wantWitness then BmNonPlanar (findCyclePathAndIsolate (vFail, curDfi))
              else BmNonPlanar {kuratowskiKind = K5, edges = []}
          | NONE =>
              (* Step 6: Propagate bicompFlipped top-down and extract simple dartOrder *)
              let
                val globalFlip = Array.array (n, false)
                fun propFlip d =
                  if d >= n then ()
                  else
                    let
                      val u = Array.sub (vOfDfi, d)
                      val p = Array.sub (dfsParent, u)
                    in
                      if p >= 0 then
                        let
                          val pf = Array.sub (globalFlip, p)
                          val bf = Array.sub (bicompFlipped, u)
                        in
                          Array.update (globalFlip, u, (pf andalso not bf) orelse (not pf andalso bf))
                        end
                      else ();
                      propFlip (d + 1)
                    end
                val () = propFlip 0

                fun walkCircular (x : int, reversed : bool, acc : int list) : int list =
                  let
                    val first = if reversed then Array.sub (link1, x) else Array.sub (link0, x)
                    fun walk (cur, prev, ds) =
                      if cur = x then List.rev ds
                      else
                        let
                          val nxt =
                            if Array.sub (link0, cur) = prev then Array.sub (link1, cur)
                            else Array.sub (link0, cur)
                        in
                          walk (nxt, cur, Array.sub (arcDartId, cur) :: ds)
                        end
                  in
                    if first = x then acc
                    else walk (first, x, []) @ acc
                  end

                (* Attach any unmerged bicomp roots n+c onto dfsParent[c] *)
                val unmergedChildren = Array.array (n, [])
                fun collectUnmerged c =
                  if c >= n then ()
                  else
                    let
                      val p = Array.sub (dfsParent, c)
                      val r = n + c
                    in
                      if p >= 0 andalso not (Array.sub (mergedRoot, r)) then
                        Array.update (unmergedChildren, p, r :: Array.sub (unmergedChildren, p))
                      else ();
                      collectUnmerged (c + 1)
                    end
                val () = collectUnmerged 0

                val dartOrder = Vector.tabulate (n, fn u =>
                  let
                    val gf = Array.sub (globalFlip, u)
                    val baseDarts = walkCircular (u, gf, [])
                    val extraDarts = List.foldr (fn (r, acc) =>
                      let
                        val c = r - n
                        val childFlip = Array.sub (globalFlip, c)
                      in
                        walkCircular (r, childFlip, acc)
                      end) [] (Array.sub (unmergedChildren, u))
                  in
                    baseDarts @ extraDarts
                  end)
              in
                BmPlanar dartOrder
              end
        end
    end

  fun buildFullEmbedding (sg : simple_graph, simpleDartOrder : int list vector) : GraphEmbed.t =
    let
      val n = #n sg
      val visVec = #visEdges sg
      val numVis = Vector.length visVec
      val numSimple = #numSimple sg
      val su = #su sg
      val sv = #sv sg
      val sOrigEdge = #sOrigEdge sg
      val parMap = #parMap sg
      val selfLoops = #selfLoops sg

      val edgeEndpoints = Vector.tabulate (numVis, fn i =>
        let val (u, v, _) = Vector.sub (visVec, i)
        in (u, v)
        end)

      val loopsAt = Array.array (n, [])
      val () = List.app (fn (u, vIdx) =>
        Array.update (loopsAt, u, (2 * vIdx) :: (2 * vIdx + 1) :: Array.sub (loopsAt, u))) selfLoops

      val dartOrder = Vector.tabulate (n, fn u =>
        let
          val sDarts = Vector.sub (simpleDartOrder, u)
          fun expandDart (d, acc) =
            let
              val se = d div 2
              val isFwd = (d mod 2 = 0)
              val repVis = Array.sub (sOrigEdge, se)
              val (ru, rv, _) = Vector.sub (visVec, repVis)
              val pars = case IntMap.find (parMap, se) of SOME l => l | NONE => []
              fun dartForVis vIdx =
                let val (a, b, _) = Vector.sub (visVec, vIdx)
                in
                  if a = u then 2 * vIdx
                  else 2 * vIdx + 1
                end
              val allVis = repVis :: pars
              val orderedVis =
                if isFwd then allVis
                else List.rev allVis
              val expanded = List.map dartForVis orderedVis
            in
              List.revAppend (expanded, acc)
            end
          val dList = List.rev (List.foldl expandDart [] sDarts)
        in
          dList @ Array.sub (loopsAt, u)
        end)
    in
      GraphEmbed.fromRotationSystem {
        nodeCount = n,
        edgeEndpoints = edgeEndpoints,
        dartOrder = dartOrder,
        outerFaceDart = NONE
      }
    end

  fun testPlanarityWithLimits (lim : GraphLimits.limits) (vw : GraphCsr.view) : planarity_result =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val () = GraphLimits.checkNodes (lim, n)
      val () = GraphLimits.checkEdges (lim, m)
      val (nVis, visList) = extractVisibleEdges vw
      val sg = extractSimpleFromEdges (nVis, visList)
    in
      case runBoyerMyrvold (sg, true) of
        BmPlanar sOrder =>
          Planar (buildFullEmbedding (sg, sOrder))
      | BmNonPlanar {kuratowskiKind, edges} =>
          NonPlanar {kuratowskiKind = kuratowskiKind, edges = edges}
    end

  fun testPlanarity (vw : GraphCsr.view) : planarity_result =
    testPlanarityWithLimits GraphLimits.defaultLimits vw

  fun isPlanar (vw : GraphCsr.view) : bool =
    let
      val (nVis, visList) = extractVisibleEdges vw
      val sg = extractSimpleFromEdges (nVis, visList)
    in
      case runBoyerMyrvold (sg, false) of
        BmPlanar _ => true
      | BmNonPlanar _ => false
    end

  (* ---- Maximal planar subgraph ---- *)

  fun maximalPlanarSubgraph (vw : GraphCsr.view) : maximal_planar_result =
    let
      val (n, visList) = extractVisibleEdges vw
      val sg = extractSimpleFromEdges (n, visList)
      val visVec = #visEdges sg
      val numVis = Vector.length visVec
      val numSimple = #numSimple sg
      val su = #su sg
      val sv = #sv sg
      val sOrig = #sOrigEdge sg
      val parMap = #parMap sg
    in
      case runBoyerMyrvold (sg, false) of
        BmPlanar sOrder =>
          let
            val emb = buildFullEmbedding (sg, sOrder)
            val keptEdges = List.tabulate (numVis, fn i => #3 (Vector.sub (visVec, i)))
            val csrEdges = List.tabulate (numVis, fn i =>
              let val (u, v, _) = Vector.sub (visVec, i) in (u, v) end)
            val planarCsr = GraphCsr.fromEdgesUnweighted {
              direction = GraphCsr.Undirected,
              nodeCount = n,
              edges = csrEdges
            }
          in
            {planar = planarCsr, keptEdges = keptEdges, omittedEdges = [], embedding = emb}
          end
      | BmNonPlanar _ =>
          let
            (* Kruskal-style spanning forest first (guaranteed planar), then batched greedy addition *)
            val parentUF = Array.tabulate (n, fn i => i)
            fun findUF x =
              let
                fun root r =
                  if Array.sub (parentUF, r) = r then r
                  else root (Array.sub (parentUF, r))
                val r = root x
                fun compress c =
                  if c = r then r
                  else
                    let val nx = Array.sub (parentUF, c)
                    in Array.update (parentUF, c, r); compress nx
                    end
              in
                compress x
              end
            val keptSimple = Array.array (numSimple, false)
            val treeSimple = DynArray.new (n, 0)
            val nonTreeSimple = DynArray.new (numSimple, 0)
            fun splitEdges s =
              if s >= numSimple then ()
              else
                let
                  val ru = findUF (Array.sub (su, s))
                  val rv = findUF (Array.sub (sv, s))
                in
                  if ru <> rv then
                    (Array.update (parentUF, ru, rv);
                     Array.update (keptSimple, s, true);
                     DynArray.push (treeSimple, s))
                  else DynArray.push (nonTreeSimple, s);
                  splitEdges (s + 1)
                end
            val () = splitEdges 0

            val currentList = ref (List.map (fn s => (Array.sub (su, s), Array.sub (sv, s), 0))
              (DynArray.toList treeSimple))

            fun testBatch candIdxs =
              let
                val candPairs = List.map (fn s => (Array.sub (su, s), Array.sub (sv, s), 0)) candIdxs
                val sgTest = extractSimpleFromEdges (n, !currentList @ candPairs)
              in
                case runBoyerMyrvold (sgTest, false) of
                  BmPlanar _ => true
                | BmNonPlanar _ => false
              end

            (* Iterative batch/bisection greedy addition *)
            val remVec = DynArray.toVector nonTreeSimple
            val remLen = Vector.length remVec
            val stack = DynArray.new (64, (0, 0))
            val batchSize = 32
            fun pushInitial i =
              if i >= remLen then ()
              else
                let val hi = Int.min (remLen, i + batchSize)
                in
                  DynArray.push (stack, (i, hi));
                  pushInitial hi
                end
            (* Push in reverse order so popping processes low-to-high *)
            val chunksRev =
              let
                fun f (i, acc) =
                  if i >= remLen then acc
                  else
                    let val hi = Int.min (remLen, i + batchSize)
                    in f (hi, (i, hi) :: acc)
                    end
              in f (0, []) end
            val () = List.app (fn p => DynArray.push (stack, p)) chunksRev

            fun processBatches () =
              case DynArray.pop stack of
                NONE => ()
              | SOME (lo, hi) =>
                  if lo >= hi then processBatches ()
                  else if hi - lo = 1 then
                    let val s = Vector.sub (remVec, lo)
                    in
                      if testBatch [s] then
                        (Array.update (keptSimple, s, true);
                         currentList := (Array.sub (su, s), Array.sub (sv, s), 0) :: !currentList)
                      else ();
                      processBatches ()
                    end
                  else
                    let
                      val candIdxs = List.tabulate (hi - lo, fn k => Vector.sub (remVec, lo + k))
                    in
                      if testBatch candIdxs then
                        (List.app (fn s =>
                           (Array.update (keptSimple, s, true);
                            currentList := (Array.sub (su, s), Array.sub (sv, s), 0) :: !currentList)) candIdxs;
                         processBatches ())
                      else
                        let val mid = lo + (hi - lo) div 2
                        in
                          DynArray.push (stack, (mid, hi));
                          DynArray.push (stack, (lo, mid));
                          processBatches ()
                        end
                    end
            val () = processBatches ()

            (* Include all self-loops and parallel copies of kept simple edges *)
            val keptVis = Array.array (numVis, false)
            val () = List.app (fn (_, vIdx) => Array.update (keptVis, vIdx, true)) (#selfLoops sg)
            fun markSimple s =
              if s >= numSimple then ()
              else
                (if Array.sub (keptSimple, s) then
                   (Array.update (keptVis, Array.sub (sOrig, s), true);
                    case IntMap.find (parMap, s) of
                      SOME l => List.app (fn vIdx => Array.update (keptVis, vIdx, true)) l
                    | NONE => ())
                 else ();
                 markSimple (s + 1))
            val () = markSimple 0

            fun partitionVis (i, keptAcc, omitAcc, subVisAcc) =
              if i >= numVis then (List.rev keptAcc, List.rev omitAcc, List.rev subVisAcc)
              else
                let val (u, v, origE) = Vector.sub (visVec, i)
                in
                  if Array.sub (keptVis, i) then
                    partitionVis (i + 1, origE :: keptAcc, omitAcc, (u, v, origE) :: subVisAcc)
                  else
                    partitionVis (i + 1, keptAcc, origE :: omitAcc, subVisAcc)
                end
            val (keptEdges, omittedEdges, subVisList) = partitionVis (0, [], [], [])
            val sgFinal = extractSimpleFromEdges (n, subVisList)
            val emb =
              case runBoyerMyrvold (sgFinal, false) of
                BmPlanar sOrder => buildFullEmbedding (sgFinal, sOrder)
              | BmNonPlanar _ =>
                  GraphError.fail (GraphError.NotPlanar, "internal error in maximalPlanarSubgraph")
            val planarCsr = GraphCsr.fromEdgesUnweighted {
              direction = GraphCsr.Undirected,
              nodeCount = n,
              edges = List.map (fn (u, v, _) => (u, v)) subVisList
            }
          in
            {planar = planarCsr, keptEdges = keptEdges, omittedEdges = omittedEdges, embedding = emb}
          end
    end

  (* ---- Edge re-insertion planarization via shortest path in GraphEmbed.dualGraph ---- *)

  fun planarizeWithLimits (lim : GraphLimits.limits) (vw : GraphCsr.view) : planarize_result =
    let
      val nBase = GraphCsr.viewNodeCount vw
      val mBase = GraphCsr.viewEdgeCount vw
      val () = GraphLimits.checkNodes (lim, nBase)
      val () = GraphLimits.checkEdges (lim, mBase)
      val mpr = maximalPlanarSubgraph vw
      val keptEdges = #keptEdges mpr
      val omittedEdges = #omittedEdges mpr
    in
      if null omittedEdges then
        let
          val segArr = Array.array (mBase, [])
          fun assignSeg (idx, []) = ()
            | assignSeg (idx, e :: es) =
                (Array.update (segArr, e, [idx]);
                 assignSeg (idx + 1, es))
          val () = assignSeg (0, keptEdges)
        in
          {
            planarGraph = #planar mpr,
            embedding = #embedding mpr,
            crossings = [],
            edgeSegments = Array.vector segArr
          }
        end
      else
        let
          (* Mutable planar rotation state for iterative edge re-insertion *)
          val curNodeCount = ref nBase
          val curEdgeList = DynArray.new (mBase + 64, (0, 0))
          val curOrigEdge = DynArray.new (mBase + 64, 0)
          val segMap = Array.array (mBase, [])

          val emb0 = #embedding mpr
          val keptVec = Vector.fromList keptEdges
          val numKept = Vector.length keptVec
          fun initEdges e =
            if e >= numKept then ()
            else
              let
                val origE = Vector.sub (keptVec, e)
                val u = GraphEmbed.origin (emb0, 2 * e)
                val v = GraphEmbed.target (emb0, 2 * e)
              in
                DynArray.push (curEdgeList, (u, v));
                DynArray.push (curOrigEdge, origE);
                Array.update (segMap, origE, [e]);
                initEdges (e + 1)
              end
          val () = initEdges 0

          val curDartOrder = DynArray.fromVector (Vector.tabulate (nBase, fn u => GraphEmbed.vertexDarts (emb0, u)))

          val curEmb = ref emb0
          val crossingsAcc = ref []
          val crossingCount = ref 0

          fun insertAfterInList (xs : int list, target : int, newItem : int) : int list =
            let
              fun loop [] = xs @ [newItem]
                | loop (y :: ys) =
                    if y = target then y :: newItem :: ys
                    else y :: loop ys
            in
              loop xs
            end

          fun replaceDartInList (xs : int list, oldD : int, newD : int) : int list =
            List.map (fn d => if d = oldD then newD else d) xs

          fun rebuildEmb () =
            let
              val nCur = !curNodeCount
              val eps = DynArray.toVector curEdgeList
              val dOrd = DynArray.toVector curDartOrder
            in
              curEmb := GraphEmbed.fromRotationSystem {
                nodeCount = nCur,
                edgeEndpoints = eps,
                dartOrder = dOrd,
                outerFaceDart = NONE
              }
            end

          fun reinsertEdge (origE : edge_id) =
            let
              val emb = !curEmb
              val (u, v) = GraphCsr.viewEdgeEndpoints (vw, origE)
              val uDarts = GraphEmbed.vertexDarts (emb, u)
              val vDarts = GraphEmbed.vertexDarts (emb, v)
              val fCount = GraphEmbed.faceCount emb
              val uFaces = ListSort.sortUnique Int.compare (List.map (fn d => GraphEmbed.face (emb, d)) uDarts)
              val vFaces = ListSort.sortUnique Int.compare (List.map (fn d => GraphEmbed.face (emb, d)) vDarts)
              val vFaceArr = Array.array (fCount, false)
              val () = List.app (fn f => Array.update (vFaceArr, f, true)) vFaces

              fun findCommonFace [] = NONE
                | findCommonFace (f :: fs) =
                    if Array.sub (vFaceArr, f) then SOME f else findCommonFace fs
            in
              if u = v then
                (* Self-loop: insert consecutively in u's dart list *)
                let
                  val eIdx = DynArray.length curEdgeList
                  val d0 = 2 * eIdx
                  val d1 = 2 * eIdx + 1
                in
                  DynArray.push (curEdgeList, (u, u));
                  DynArray.push (curOrigEdge, origE);
                  Array.update (segMap, origE, [eIdx]);
                  DynArray.update (curDartOrder, u, DynArray.sub (curDartOrder, u) @ [d0, d1]);
                  rebuildEmb ()
                end
              else if null uDarts orelse null vDarts then
                (* At least one endpoint is isolated -> 0 crossings *)
                let
                  val eIdx = DynArray.length curEdgeList
                  val d0 = 2 * eIdx
                  val d1 = 2 * eIdx + 1
                  fun attachDart (node, dNew, dList) =
                    case dList of
                      [] => DynArray.update (curDartOrder, node, [dNew])
                    | dAnchor :: _ =>
                        DynArray.update (curDartOrder, node,
                          insertAfterInList (DynArray.sub (curDartOrder, node), dAnchor, dNew))
                in
                  DynArray.push (curEdgeList, (u, v));
                  DynArray.push (curOrigEdge, origE);
                  Array.update (segMap, origE, [eIdx]);
                  attachDart (u, d0, uDarts);
                  attachDart (v, d1, vDarts);
                  rebuildEmb ()
                end
              else
                case findCommonFace uFaces of
                  SOME commonF =>
                    (* Share a face -> 0 crossings *)
                    let
                      val eIdx = DynArray.length curEdgeList
                      val d0 = 2 * eIdx
                      val d1 = 2 * eIdx + 1
                      val du = valOf (List.find (fn d => GraphEmbed.face (emb, d) = commonF) uDarts)
                      val dv = valOf (List.find (fn d => GraphEmbed.face (emb, d) = commonF) vDarts)
                    in
                      DynArray.push (curEdgeList, (u, v));
                      DynArray.push (curOrigEdge, origE);
                      Array.update (segMap, origE, [eIdx]);
                      DynArray.update (curDartOrder, u, insertAfterInList (DynArray.sub (curDartOrder, u), du, d0));
                      DynArray.update (curDartOrder, v, insertAfterInList (DynArray.sub (curDartOrder, v), dv, d1));
                      rebuildEmb ()
                    end
                | NONE =>
                    (* Shortest path in GraphEmbed.dualGraph from uFaces to vFaces *)
                    let
                      val dual = GraphEmbed.dualGraph emb
                      val visF = Array.array (fCount, false)
                      val parF = Array.array (fCount, ~1)
                      val parDart = Array.array (fCount, ~1)
                      val bfsQ = DynArray.new (Int.min (fCount, 64), 0)
                      val () = List.app (fn f =>
                        (Array.update (visF, f, true);
                         DynArray.push (bfsQ, f))) uFaces
                      fun bfs i =
                        if i >= DynArray.length bfsQ then NONE
                        else
                          let
                            val f = DynArray.sub (bfsQ, i)
                            val nbrEdges = Graph.outEdges (dual, f)
                            fun scan [] = bfs (i + 1)
                              | scan ((_, nf, dDual) :: rest) =
                                  if not (Array.sub (visF, nf)) then
                                    let
                                      (* dDual is dart between f and nf; orient dart from f to nf *)
                                      val crossedDart =
                                        if GraphEmbed.face (emb, dDual) = f then dDual
                                        else GraphEmbed.twin (emb, dDual)
                                    in
                                      Array.update (visF, nf, true);
                                      Array.update (parF, nf, f);
                                      Array.update (parDart, nf, crossedDart);
                                      if Array.sub (vFaceArr, nf) then SOME nf
                                      else (DynArray.push (bfsQ, nf); scan rest)
                                    end
                                  else scan rest
                          in
                            scan nbrEdges
                          end
                    in
                      case bfs 0 of
                        NONE =>
                          (* Disconnected components -> 0 crossings! Merge via outer darts *)
                          let
                            val eIdx = DynArray.length curEdgeList
                            val d0 = 2 * eIdx
                            val d1 = 2 * eIdx + 1
                          in
                            DynArray.push (curEdgeList, (u, v));
                            DynArray.push (curOrigEdge, origE);
                            Array.update (segMap, origE, [eIdx]);
                            DynArray.update (curDartOrder, u,
                              insertAfterInList (DynArray.sub (curDartOrder, u), hd uDarts, d0));
                            DynArray.update (curDartOrder, v,
                              insertAfterInList (DynArray.sub (curDartOrder, v), hd vDarts, d1));
                            rebuildEmb ()
                          end
                      | SOME endF =>
                          let
                            fun recCross (f, acc) =
                              let val d = Array.sub (parDart, f)
                              in
                                if d < 0 then (f, acc)
                                else recCross (Array.sub (parF, f), d :: acc)
                              end
                            val (startF, crossedDarts) = recCross (endF, [])
                            val kCross = List.length crossedDarts
                            val () = crossingCount := !crossingCount + kCross
                            val () =
                              if !crossingCount > #maxCrossings lim then
                                GraphError.fail (GraphError.LimitExceeded,
                                  "crossing count exceeded maxCrossings " ^ Int.toString (#maxCrossings lim))
                              else ()
                            val () = GraphLimits.checkNodes (lim, !curNodeCount + kCross)

                            (* Create kCross dummy crossing vertices and split each crossed edge *)
                            val dummyNodes = List.tabulate (kCross, fn _ =>
                              let val nid = !curNodeCount
                              in curNodeCount := nid + 1; DynArray.push (curDartOrder, []); nid end)

                            (* Route chain u -> x0 -> x1 -> ... -> v *)
                            val chainNodes = u :: dummyNodes @ [v]
                            val newSegIds = DynArray.new (kCross + 1, 0)

                            fun addChainEdges (cNode :: nextNode :: restNodes) =
                                  let val eIdx = DynArray.length curEdgeList
                                  in
                                    DynArray.push (curEdgeList, (cNode, nextNode));
                                    DynArray.push (curOrigEdge, origE);
                                    DynArray.push (newSegIds, eIdx);
                                    addChainEdges (nextNode :: restNodes)
                                  end
                              | addChainEdges _ = ()
                            val () = addChainEdges chainNodes
                            val segVec = DynArray.toVector newSegIds
                            val () = Array.update (segMap, origE, DynArray.toList newSegIds)

                            (* Attach start dart at u into startF *)
                            val duStart = valOf (List.find (fn d => GraphEmbed.face (emb, d) = startF) uDarts)
                            val dChain0 = 2 * Vector.sub (segVec, 0)
                            val () = DynArray.update (curDartOrder, u,
                              insertAfterInList (DynArray.sub (curDartOrder, u), duStart, dChain0))

                            (* Split each crossed edge and set 4-valent CCW dart order at dummy node *)
                            val crossedVec = Vector.fromList crossedDarts
                            val dummyVec = Vector.fromList dummyNodes
                            fun splitAt idx =
                              if idx >= kCross then ()
                              else
                                let
                                  val dCross = Vector.sub (crossedVec, idx)
                                  val xNode = Vector.sub (dummyVec, idx)
                                  val oldSegE = dCross div 2
                                  val origCrossedE = DynArray.sub (curOrigEdge, oldSegE)
                                  val aNode = GraphEmbed.origin (emb, dCross)
                                  val bNode = GraphEmbed.target (emb, dCross)
                                  val dOldAtB = GraphEmbed.twin (emb, dCross)
                                  val newHalfE = DynArray.length curEdgeList
                                  val () =
                                    if dCross = 2 * oldSegE then
                                      DynArray.update (curEdgeList, oldSegE, (aNode, xNode))
                                    else
                                      DynArray.update (curEdgeList, oldSegE, (xNode, aNode))
                                  val () = DynArray.push (curEdgeList, (xNode, bNode))
                                  val () = DynArray.push (curOrigEdge, origCrossedE)

                                  val oldSegs = Array.sub (segMap, origCrossedE)
                                  val updatedSegs = List.concat (List.map (fn s =>
                                    if s = oldSegE then
                                      if dCross = 2 * oldSegE then [oldSegE, newHalfE]
                                      else [newHalfE, oldSegE]
                                    else [s]) oldSegs)
                                  val () = Array.update (segMap, origCrossedE, updatedSegs)

                                  val () = DynArray.update (curDartOrder, bNode,
                                    replaceDartInList (DynArray.sub (curDartOrder, bNode), dOldAtB, 2 * newHalfE + 1))

                                  val dXA = dOldAtB
                                  val dXB = 2 * newHalfE
                                  val dIn = 2 * Vector.sub (segVec, idx) + 1
                                  val dOut = 2 * Vector.sub (segVec, idx + 1)
                                in
                                  (* dCross goes aNode -> bNode with prevFace on its LEFT.
                                     Looking along a->x->b: West = prevFace (dIn), North = b (dXB),
                                     East = nextFace (dOut), South = a (dXA).
                                     CCW around x: [dXB, dIn, dXA, dOut] *)
                                  DynArray.update (curDartOrder, xNode, [dXB, dIn, dXA, dOut]);
                                  crossingsAcc := {node = xNode, edge1 = origCrossedE, edge2 = origE} :: !crossingsAcc;
                                  splitAt (idx + 1)
                                end
                            val () = splitAt 0

                            (* Attach final dart at v into endF *)
                            val dvEnd = valOf (List.find (fn d => GraphEmbed.face (emb, d) = endF) vDarts)
                            val dChainLast = 2 * Vector.sub (segVec, kCross) + 1
                            val () = DynArray.update (curDartOrder, v,
                              insertAfterInList (DynArray.sub (curDartOrder, v), dvEnd, dChainLast))
                          in
                            rebuildEmb ()
                          end
                    end
            end

          val () = List.app reinsertEdge omittedEdges
          val nFinal = !curNodeCount
          val finalEdges = DynArray.toList curEdgeList
          val () = GraphLimits.checkEdges (lim, List.length finalEdges)
          val finalCsr = GraphCsr.fromEdgesUnweighted {
            direction = GraphCsr.Undirected,
            nodeCount = nFinal,
            edges = finalEdges
          }
        in
          {
            planarGraph = finalCsr,
            embedding = !curEmb,
            crossings = List.rev (!crossingsAcc),
            edgeSegments = Array.vector segMap
          }
        end
    end

  fun planarize (vw : GraphCsr.view) : planarize_result =
    planarizeWithLimits GraphLimits.defaultLimits vw
end
