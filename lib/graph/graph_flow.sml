(* Maximum flow, minimum s-t cut, Stoer-Wagner global min-cut, Gomory-Hu cut
   trees, Successive Shortest Path, and Network Simplex min-cost flow.

   Implements: GRAPH_FLOW *)
structure GraphFlow :> GRAPH_FLOW =
struct
  type node_id = GraphCsr.node_id
  type edge_id = GraphCsr.edge_id

  type max_flow_result = {
    source : node_id,
    sink : node_id,
    maxFlow : real,
    edgeFlows : real vector
  }

  type st_cut_result = {
    source : node_id,
    sink : node_id,
    cutValue : real,
    sourceSide : node_id list,
    sinkSide : node_id list,
    inSourceSide : bool vector,
    cutEdges : edge_id list
  }

  type global_cut_result = {
    cutValue : real,
    sideA : node_id list,
    sideB : node_id list,
    inSideA : bool vector,
    cutEdges : edge_id list
  }

  type gomory_hu_tree = {
    nodes : node_id list,
    treeEdges : {u : node_id, v : node_id, cutValue : real} list,
    parent : node_id option vector
  }

  type mcf_spec = {
    graph : GraphCsr.view,
    supply : real vector,
    lower : real vector option,
    capacity : real vector,
    cost : real vector
  }

  datatype mcf_status =
      McfOptimal
    | McfInfeasible
    | McfUnbounded

  type mcf_result = {
    status : mcf_status,
    totalCost : real,
    edgeFlows : real vector,
    potentials : real vector
  }

  fun checkVisibleNode (vw : GraphCsr.view, u : node_id) : unit =
    let val n = GraphCsr.viewNodeCount vw
    in
      if u < 0 orelse u >= n then
        GraphError.fail (GraphError.InvalidNode,
          "node " ^ Int.toString u ^ " out of range 0.." ^ Int.toString (n - 1))
      else if not (GraphCsr.viewHasNode (vw, u)) then
        GraphError.fail (GraphError.InvalidNode,
          "node " ^ Int.toString u ^ " is filtered out")
      else ()
    end

  fun checkNonNegFinite (x : real, what : string) : unit =
    if not (Real.isFinite x) orelse x < 0.0 then
      GraphError.fail (GraphError.InvalidArgument, what ^ " must be finite and non-negative")
    else ()

  fun activeNodesList (vw : GraphCsr.view) : node_id list =
    let
      val n = GraphCsr.viewNodeCount vw
      fun loop (i, acc) =
        if i < 0 then acc
        else if GraphCsr.viewHasNode (vw, i) then loop (i - 1, i :: acc)
        else loop (i - 1, acc)
    in
      loop (n - 1, [])
    end

  (* ---- Shared residual network for max-flow ---- *)

  type flow_net = {
    n : int,
    m : int,
    numVisEdges : int,
    head : int array,
    toNode : int array,
    nextArc : int array,
    cap : real array,
    origCap : real array,
    edgeArc : int array, (* edge_id -> forward arc index, or ~1 if skipped *)
    maxCap : real
  }

  fun buildFlowNet (vw : GraphCsr.view) : flow_net =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val visEdgesDyn = DynArray.new (Int.max (16, m), 0)
      val maxCRef = ref 0.0
      val () =
        let
          fun scan e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (vw, e) then
                 let
                   val c = GraphCsr.viewEdgeWeight (vw, e)
                   val () = checkNonNegFinite (c, "edge capacity")
                   val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                 in
                   if c > !maxCRef then maxCRef := c else ();
                   if u <> v then DynArray.push (visEdgesDyn, e) else ()
                 end
               else ();
               scan (e + 1))
        in scan 0 end
      val k = DynArray.length visEdgesDyn
      val numArcs = 2 * k
      val head = Array.array (n, ~1)
      val toNode = Array.array (numArcs, 0)
      val nextArc = Array.array (numArcs, ~1)
      val cap = Array.array (numArcs, 0.0)
      val origCap = Array.array (numArcs, 0.0)
      val edgeArc = Array.array (m, ~1)
      val () =
        let
          fun addEdges i =
            if i >= k then ()
            else
              let
                val e = DynArray.sub (visEdgesDyn, i)
                val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                val c = GraphCsr.viewEdgeWeight (vw, e)
                val isDir = GraphCsr.viewEdgeDirected (vw, e)
                val aFwd = 2 * i
                val aRev = aFwd + 1
                val revCap = if isDir then 0.0 else c
              in
                Array.update (edgeArc, e, aFwd);
                Array.update (toNode, aFwd, v);
                Array.update (nextArc, aFwd, Array.sub (head, u));
                Array.update (head, u, aFwd);
                Array.update (cap, aFwd, c);
                Array.update (origCap, aFwd, c);

                Array.update (toNode, aRev, u);
                Array.update (nextArc, aRev, Array.sub (head, v));
                Array.update (head, v, aRev);
                Array.update (cap, aRev, revCap);
                Array.update (origCap, aRev, revCap);
                addEdges (i + 1)
              end
        in addEdges 0 end
    in
      {
        n = n,
        m = m,
        numVisEdges = k,
        head = head,
        toNode = toNode,
        nextArc = nextArc,
        cap = cap,
        origCap = origCap,
        edgeArc = edgeArc,
        maxCap = !maxCRef
      }
    end

  fun revOf (a : int) : int =
    if a mod 2 = 0 then a + 1 else a - 1

  fun extractEdgeFlows (net : flow_net) : real vector =
    let
      val m = #m net
      val edgeArc = #edgeArc net
      val cap = #cap net
      val origCap = #origCap net
    in
      Vector.tabulate (m, fn e =>
        let val a = Array.sub (edgeArc, e)
        in
          if a < 0 then 0.0
          else Array.sub (origCap, a) - Array.sub (cap, a)
        end)
    end

  (* ---- Dinic with capacity scaling (iterative blocking-flow DFS) ---- *)

  fun dinic (vw : GraphCsr.view, src : node_id, dst : node_id) : max_flow_result =
    let
      val () = checkVisibleNode (vw, src)
      val () = checkVisibleNode (vw, dst)
      val () =
        if src = dst then
          GraphError.fail (GraphError.InvalidArgument, "source and sink must be distinct")
        else ()
      val net = buildFlowNet vw
      val n = #n net
      val head = #head net
      val toNode = #toNode net
      val nextArc = #nextArc net
      val cap = #cap net
      val maxC = #maxCap net
      val eps = 1.0e~13 * maxC
      val totalFlow = ref 0.0
    in
      if maxC <= 0.0 then
        {source = src, sink = dst, maxFlow = 0.0, edgeFlows = Vector.tabulate (#m net, fn _ => 0.0)}
      else
        let
          val level = Array.array (n, ~1)
          val curArc = Array.array (n, ~1)
          val q = Array.array (n, 0)
          val stkNode = Array.array (n, 0)
          val stkArc = Array.array (n, ~1)
          val stkLim = Array.array (n, 0.0)

          fun bfs (thresh : real) : bool =
            let
              val () = Array.modify (fn _ => ~1) level
              val () = Array.update (level, src, 0)
              val () = Array.update (q, 0, src)
              val tail = ref 1
              fun loop h =
                if h >= !tail then ()
                else
                  let
                    val u = Array.sub (q, h)
                    val lu = Array.sub (level, u)
                    fun scan a =
                      if a < 0 then ()
                      else
                        let
                          val v = Array.sub (toNode, a)
                          val c = Array.sub (cap, a)
                        in
                          if Array.sub (level, v) < 0 andalso c > thresh then
                            (Array.update (level, v, lu + 1);
                             Array.update (q, !tail, v);
                             tail := !tail + 1)
                          else ();
                          scan (Array.sub (nextArc, a))
                        end
                  in
                    scan (Array.sub (head, u));
                    loop (h + 1)
                  end
              val () = loop 0
            in
              Array.sub (level, dst) >= 0
            end

          fun blockingDfs (thresh : real) : unit =
            let
              val () =
                let
                  fun initCur i =
                    if i >= n then ()
                    else (Array.update (curArc, i, Array.sub (head, i)); initCur (i + 1))
                in initCur 0 end
              val sp = ref 1
              val () =
                (Array.update (stkNode, 0, src);
                 Array.update (stkArc, 0, Array.sub (curArc, src));
                 Array.update (stkLim, 0, Real.posInf))

              fun dfsLoop () =
                if !sp <= 0 then ()
                else
                  let
                    val topIdx = !sp - 1
                    val u = Array.sub (stkNode, topIdx)
                    val a = Array.sub (stkArc, topIdx)
                    val lim = Array.sub (stkLim, topIdx)
                  in
                    if u = dst then
                      let
                        val pushed = lim
                        val () = totalFlow := !totalFlow + pushed
                        val firstSat = ref ~1
                        fun aug k =
                          if k >= topIdx then ()
                          else
                            let
                              val ak = Array.sub (stkArc, k)
                              val newC = Array.sub (cap, ak) - pushed
                              val r = revOf ak
                            in
                              Array.update (cap, ak, newC);
                              Array.update (cap, r, Array.sub (cap, r) + pushed);
                              if !firstSat < 0 andalso not (newC > thresh) then
                                firstSat := k
                              else ();
                              aug (k + 1)
                            end
                        val () = aug 0
                        val satK = if !firstSat < 0 then 0 else !firstSat
                        fun adjustLim k =
                          if k > satK then ()
                          else
                            (if k > 0 then
                               Array.update (stkLim, k, Array.sub (stkLim, k) - pushed)
                             else ();
                             adjustLim (k + 1))
                        val () = adjustLim 0
                        val uSat = Array.sub (stkNode, satK)
                        val aSatNext = Array.sub (nextArc, Array.sub (stkArc, satK))
                      in
                        sp := satK + 1;
                        Array.update (curArc, uSat, aSatNext);
                        Array.update (stkArc, satK, aSatNext);
                        dfsLoop ()
                      end
                    else if a < 0 then
                      (sp := topIdx;
                       if topIdx > 0 then
                         let
                           val pIdx = topIdx - 1
                           val pNode = Array.sub (stkNode, pIdx)
                           val pNext = Array.sub (nextArc, Array.sub (stkArc, pIdx))
                         in
                           Array.update (curArc, pNode, pNext);
                           Array.update (stkArc, pIdx, pNext)
                         end
                       else ();
                       dfsLoop ())
                    else
                      let
                        val v = Array.sub (toNode, a)
                        val c = Array.sub (cap, a)
                      in
                        if Array.sub (level, v) = Array.sub (level, u) + 1 andalso c > thresh then
                          let val nextLim = Real.min (lim, c)
                          in
                            Array.update (stkNode, !sp, v);
                            Array.update (stkArc, !sp, Array.sub (curArc, v));
                            Array.update (stkLim, !sp, nextLim);
                            sp := !sp + 1;
                            dfsLoop ()
                          end
                        else
                          let val aNext = Array.sub (nextArc, a)
                          in
                            Array.update (curArc, u, aNext);
                            Array.update (stkArc, topIdx, aNext);
                            dfsLoop ()
                          end
                      end
                  end
            in
              dfsLoop ()
            end

          (* Compute initial scale power of 2 <= maxC *)
          val initScale =
            let
              fun up s = if s * 2.0 <= maxC then up (s * 2.0) else s
              fun down s = if s > maxC andalso s > eps then down (s * 0.5) else s
            in
              if maxC >= 1.0 then up 1.0 else down 1.0
            end

          fun scalePhases s =
            if s <= eps * 2.0 then
              (* Final exact pass with eps *)
              let
                fun finalLoop () =
                  if bfs eps then (blockingDfs eps; finalLoop ()) else ()
              in finalLoop () end
            else
              let
                val thresh = s * 0.999999
                fun phaseLoop () =
                  if bfs thresh then (blockingDfs thresh; phaseLoop ()) else ()
              in
                phaseLoop ();
                scalePhases (s * 0.5)
              end

          val () = scalePhases initScale
        in
          {
            source = src,
            sink = dst,
            maxFlow = !totalFlow,
            edgeFlows = extractEdgeFlows net
          }
        end
    end

  (* ---- Highest-label Push-Relabel with global & gap relabeling ---- *)

  fun pushRelabel (vw : GraphCsr.view, src : node_id, dst : node_id) : max_flow_result =
    let
      val () = checkVisibleNode (vw, src)
      val () = checkVisibleNode (vw, dst)
      val () =
        if src = dst then
          GraphError.fail (GraphError.InvalidArgument, "source and sink must be distinct")
        else ()
      val net = buildFlowNet vw
      val n = #n net
      val head = #head net
      val toNode = #toNode net
      val nextArc = #nextArc net
      val cap = #cap net
      val maxC = #maxCap net
      val eps = 1.0e~13 * maxC
    in
      if maxC <= 0.0 then
        {source = src, sink = dst, maxFlow = 0.0, edgeFlows = Vector.tabulate (#m net, fn _ => 0.0)}
      else
        let
          val height = Array.array (n, n)
          val excess = Array.array (n, 0.0)
          val curArc = Array.tabulate (n, fn i => Array.sub (head, i))
          val numHeights = 2 * n + 2
          val countH = Array.array (numHeights, 0)
          val buckets = Array.array (n, ~1)
          val nextActive = Array.array (n, ~1)
          val inBucket = Array.array (n, false)
          val maxH = ref ~1
          val q = Array.array (n, 0)
          val relabels = ref 0

          fun addActive u =
            let val hu = Array.sub (height, u)
            in
              if u <> src andalso u <> dst andalso hu < n
                 andalso not (Array.sub (inBucket, u)) andalso Array.sub (excess, u) > eps then
                (Array.update (inBucket, u, true);
                 Array.update (nextActive, u, Array.sub (buckets, hu));
                 Array.update (buckets, hu, u);
                 if hu > !maxH then maxH := hu else ())
              else ()
            end

          fun popHighest () =
            let
              fun findH h =
                if h < 0 then (maxH := ~1; NONE)
                else
                  let val u = Array.sub (buckets, h)
                  in
                    if u < 0 then findH (h - 1)
                    else
                      (Array.update (buckets, h, Array.sub (nextActive, u));
                       Array.update (nextActive, u, ~1);
                       Array.update (inBucket, u, false);
                       maxH := h;
                       SOME u)
                  end
            in
              findH (!maxH)
            end

          fun globalRelabel (target : node_id, forbidden : node_id) : unit =
            let
              val () =
                let
                  fun clr i =
                    if i >= n then ()
                    else
                      (Array.update (height, i, n);
                       Array.update (curArc, i, Array.sub (head, i));
                       Array.update (buckets, i, ~1);
                       Array.update (inBucket, i, false);
                       clr (i + 1))
                in clr 0 end
              val () = Array.modify (fn _ => 0) countH
              val () = Array.update (height, target, 0)
              val () = Array.update (countH, 0, 1)
              val () = Array.update (q, 0, target)
              val tail = ref 1
              fun bfs h =
                if h >= !tail then ()
                else
                  let
                    val v = Array.sub (q, h)
                    val hv = Array.sub (height, v)
                    fun scan a =
                      if a < 0 then ()
                      else
                        let
                          val u = Array.sub (toNode, a)
                          val r = revOf a
                        in
                          if u <> forbidden andalso Array.sub (height, u) = n
                             andalso Array.sub (cap, r) > eps then
                            let val nh = hv + 1
                            in
                              Array.update (height, u, nh);
                              Array.update (countH, nh, Array.sub (countH, nh) + 1);
                              Array.update (q, !tail, u);
                              tail := !tail + 1
                            end
                          else ();
                          scan (Array.sub (nextArc, a))
                        end
                  in
                    scan (Array.sub (head, v));
                    bfs (h + 1)
                  end
              val () = bfs 0
              val () = Array.update (height, forbidden, n)
              val () = maxH := ~1
              val () =
                let
                  fun react i =
                    if i >= n then ()
                    else
                      (if i <> target andalso i <> forbidden andalso Array.sub (height, i) < n
                          andalso Array.sub (excess, i) > eps then
                         addActive i
                       else ();
                       react (i + 1))
                in react 0 end
            in
              relabels := 0
            end

          fun pushArc (u : node_id, a : int) : unit =
            let
              val v = Array.sub (toNode, a)
              val d = Real.min (Array.sub (excess, u), Array.sub (cap, a))
              val r = revOf a
            in
              Array.update (cap, a, Array.sub (cap, a) - d);
              Array.update (cap, r, Array.sub (cap, r) + d);
              Array.update (excess, u, Array.sub (excess, u) - d);
              Array.update (excess, v, Array.sub (excess, v) + d);
              addActive v
            end

          fun relabel (u : node_id, target : node_id, forbidden : node_id, useGap : bool) : unit =
            let
              val oldH = Array.sub (height, u)
              val minNH = ref (2 * n)
              fun scan a =
                if a < 0 then ()
                else
                  let val v = Array.sub (toNode, a)
                  in
                    if v <> forbidden andalso Array.sub (cap, a) > eps then
                      let val hv = Array.sub (height, v)
                      in if hv + 1 < !minNH then minNH := hv + 1 else () end
                    else ();
                    scan (Array.sub (nextArc, a))
                  end
              val () = scan (Array.sub (head, u))
              val newH = !minNH
            in
              if oldH < numHeights then
                Array.update (countH, oldH, Int.max (0, Array.sub (countH, oldH) - 1))
              else ();
              Array.update (height, u, newH);
              if newH < numHeights then
                Array.update (countH, newH, Array.sub (countH, newH) + 1)
              else ();
              Array.update (curArc, u, Array.sub (head, u));
              relabels := !relabels + 1;
              if useGap andalso oldH < n andalso Array.sub (countH, oldH) = 0 then
                let
                  fun gapLift v =
                    if v >= n then ()
                    else
                      (if v <> target andalso v <> forbidden
                          andalso Array.sub (height, v) > oldH
                          andalso Array.sub (height, v) < n then
                         let val hv = Array.sub (height, v)
                         in
                           Array.update (countH, hv, Int.max (0, Array.sub (countH, hv) - 1));
                           Array.update (height, v, n)
                         end
                       else ();
                       gapLift (v + 1))
                in
                  gapLift 0
                end
              else ()
            end

          fun discharge (u : node_id, target : node_id, forbidden : node_id, useGap : bool) : unit =
            let
              fun loop () =
                if Array.sub (excess, u) <= eps orelse Array.sub (height, u) >= n then ()
                else
                  let val a = Array.sub (curArc, u)
                  in
                    if a < 0 then
                      (relabel (u, target, forbidden, useGap);
                       if Array.sub (height, u) < n then loop () else ())
                    else
                      let
                        val v = Array.sub (toNode, a)
                        val c = Array.sub (cap, a)
                      in
                        if v <> forbidden andalso c > eps
                           andalso Array.sub (height, u) = Array.sub (height, v) + 1 then
                          (pushArc (u, a);
                           if Array.sub (excess, u) > eps then loop () else ())
                        else
                          (Array.update (curArc, u, Array.sub (nextArc, a));
                           loop ())
                      end
                  end
            in
              loop ();
              if Array.sub (excess, u) > eps andalso Array.sub (height, u) < n then
                addActive u
              else ()
            end

          (* Phase 1: push maximum preflow to dst *)
          val () = globalRelabel (dst, src)
          val () =
            let
              fun saturateSrc a =
                if a < 0 then ()
                else
                  let
                    val v = Array.sub (toNode, a)
                    val c = Array.sub (cap, a)
                    val r = revOf a
                  in
                    if c > eps then
                      (Array.update (cap, a, 0.0);
                       Array.update (cap, r, Array.sub (cap, r) + c);
                       Array.update (excess, src, Array.sub (excess, src) - c);
                       Array.update (excess, v, Array.sub (excess, v) + c);
                       addActive v)
                    else ();
                    saturateSrc (Array.sub (nextArc, a))
                  end
            in
              saturateSrc (Array.sub (head, src))
            end

          fun phase1 () =
            case popHighest () of
              NONE => ()
            | SOME u =>
                (discharge (u, dst, src, true);
                 if !relabels >= 4 * n then globalRelabel (dst, src) else ();
                 phase1 ())
          val () = phase1 ()
          val flowVal = Array.sub (excess, dst)

          (* Phase 2: return remaining excess at intermediate vertices back to src *)
          val () =
            let
              fun hasLeftover i =
                if i >= n then false
                else if i <> src andalso i <> dst andalso Array.sub (excess, i) > eps then true
                else hasLeftover (i + 1)
            in
              if hasLeftover 0 then
                let
                  fun phase2 () =
                    case popHighest () of
                      NONE => ()
                    | SOME u =>
                        (discharge (u, src, dst, false);
                         if !relabels >= 4 * n then globalRelabel (src, dst) else ();
                         phase2 ())
                in
                  globalRelabel (src, dst);
                  phase2 ()
                end
              else ()
            end
        in
          {
            source = src,
            sink = dst,
            maxFlow = flowVal,
            edgeFlows = extractEdgeFlows net
          }
        end
    end

  (* ---- Edmonds-Karp ---- *)

  fun edmondsKarp (vw : GraphCsr.view, src : node_id, dst : node_id) : max_flow_result =
    let
      val () = checkVisibleNode (vw, src)
      val () = checkVisibleNode (vw, dst)
      val () =
        if src = dst then
          GraphError.fail (GraphError.InvalidArgument, "source and sink must be distinct")
        else ()
      val net = buildFlowNet vw
      val n = #n net
      val head = #head net
      val toNode = #toNode net
      val nextArc = #nextArc net
      val cap = #cap net
      val maxC = #maxCap net
      val eps = 1.0e~13 * maxC
      val totalFlow = ref 0.0
    in
      if maxC <= 0.0 then
        {source = src, sink = dst, maxFlow = 0.0, edgeFlows = Vector.tabulate (#m net, fn _ => 0.0)}
      else
        let
          val pNode = Array.array (n, ~1)
          val pArc = Array.array (n, ~1)
          val q = Array.array (n, 0)

          fun bfs () : bool =
            let
              val () = Array.modify (fn _ => ~1) pNode
              val () = Array.update (pNode, src, src)
              val () = Array.update (q, 0, src)
              val tail = ref 1
              fun loop h =
                if h >= !tail then false
                else
                  let
                    val u = Array.sub (q, h)
                    fun scan a =
                      if a < 0 then false
                      else
                        let
                          val v = Array.sub (toNode, a)
                          val c = Array.sub (cap, a)
                        in
                          if Array.sub (pNode, v) < 0 andalso c > eps then
                            (Array.update (pNode, v, u);
                             Array.update (pArc, v, a);
                             if v = dst then true
                             else
                               (Array.update (q, !tail, v);
                                tail := !tail + 1;
                                scan (Array.sub (nextArc, a))))
                          else scan (Array.sub (nextArc, a))
                        end
                  in
                    if scan (Array.sub (head, u)) then true
                    else loop (h + 1)
                  end
            in
              loop 0
            end

          fun loop () =
            if not (bfs ()) then ()
            else
              let
                fun findBottle (v, b) =
                  if v = src then b
                  else
                    let
                      val a = Array.sub (pArc, v)
                      val u = Array.sub (pNode, v)
                    in
                      findBottle (u, Real.min (b, Array.sub (cap, a)))
                    end
                val push = findBottle (dst, Real.posInf)
                fun augment v =
                  if v = src then ()
                  else
                    let
                      val a = Array.sub (pArc, v)
                      val r = revOf a
                      val u = Array.sub (pNode, v)
                    in
                      Array.update (cap, a, Array.sub (cap, a) - push);
                      Array.update (cap, r, Array.sub (cap, r) + push);
                      augment u
                    end
              in
                augment dst;
                totalFlow := !totalFlow + push;
                loop ()
              end
          val () = loop ()
        in
          {
            source = src,
            sink = dst,
            maxFlow = !totalFlow,
            edgeFlows = extractEdgeFlows net
          }
        end
    end

  (* ---- Minimum s-t cut ---- *)

  fun minStCut (vw : GraphCsr.view, src : node_id, dst : node_id) : st_cut_result =
    let
      val () = checkVisibleNode (vw, src)
      val () = checkVisibleNode (vw, dst)
      val () =
        if src = dst then
          GraphError.fail (GraphError.InvalidArgument, "source and sink must be distinct")
        else ()
      val net = buildFlowNet vw
      val n = #n net
      val m = #m net
      val head = #head net
      val toNode = #toNode net
      val nextArc = #nextArc net
      val cap = #cap net
      val maxC = #maxCap net
      val eps = 1.0e~13 * maxC

      (* Run Dinic on net directly to keep residual graph *)
      val level = Array.array (n, ~1)
      val curArc = Array.array (n, ~1)
      val q = Array.array (n, 0)
      val stkNode = Array.array (n, 0)
      val stkArc = Array.array (n, ~1)
      val stkLim = Array.array (n, 0.0)
      val flowVal = ref 0.0

      val () =
        if maxC > 0.0 then
          let
            fun bfs thresh =
              let
                val () = Array.modify (fn _ => ~1) level
                val () = Array.update (level, src, 0)
                val () = Array.update (q, 0, src)
                val tail = ref 1
                fun loop h =
                  if h >= !tail then ()
                  else
                    let
                      val u = Array.sub (q, h)
                      val lu = Array.sub (level, u)
                      fun scan a =
                        if a < 0 then ()
                        else
                          let
                            val v = Array.sub (toNode, a)
                            val c = Array.sub (cap, a)
                          in
                            if Array.sub (level, v) < 0 andalso c > thresh then
                              (Array.update (level, v, lu + 1);
                               Array.update (q, !tail, v);
                               tail := !tail + 1)
                            else ();
                            scan (Array.sub (nextArc, a))
                          end
                    in
                      scan (Array.sub (head, u));
                      loop (h + 1)
                    end
                val () = loop 0
              in
                Array.sub (level, dst) >= 0
              end
            fun blockingDfs thresh =
              let
                val () =
                  let
                    fun initCur i =
                      if i >= n then ()
                      else (Array.update (curArc, i, Array.sub (head, i)); initCur (i + 1))
                  in initCur 0 end
                val sp = ref 1
                val () =
                  (Array.update (stkNode, 0, src);
                   Array.update (stkArc, 0, Array.sub (curArc, src));
                   Array.update (stkLim, 0, Real.posInf))
                fun dfsLoop () =
                  if !sp <= 0 then ()
                  else
                    let
                      val topIdx = !sp - 1
                      val u = Array.sub (stkNode, topIdx)
                      val a = Array.sub (stkArc, topIdx)
                      val lim = Array.sub (stkLim, topIdx)
                    in
                      if u = dst then
                        let
                          val pushed = lim
                          val () = flowVal := !flowVal + pushed
                          val firstSat = ref ~1
                          fun aug k =
                            if k >= topIdx then ()
                            else
                              let
                                val ak = Array.sub (stkArc, k)
                                val newC = Array.sub (cap, ak) - pushed
                                val r = revOf ak
                              in
                                Array.update (cap, ak, newC);
                                Array.update (cap, r, Array.sub (cap, r) + pushed);
                                if !firstSat < 0 andalso not (newC > thresh) then
                                  firstSat := k
                                else ();
                                aug (k + 1)
                              end
                          val () = aug 0
                          val satK = if !firstSat < 0 then 0 else !firstSat
                          fun adjustLim k =
                            if k > satK then ()
                            else
                              (if k > 0 then
                                 Array.update (stkLim, k, Array.sub (stkLim, k) - pushed)
                               else ();
                               adjustLim (k + 1))
                          val () = adjustLim 0
                          val uSat = Array.sub (stkNode, satK)
                          val aSatNext = Array.sub (nextArc, Array.sub (stkArc, satK))
                        in
                          sp := satK + 1;
                          Array.update (curArc, uSat, aSatNext);
                          Array.update (stkArc, satK, aSatNext);
                          dfsLoop ()
                        end
                      else if a < 0 then
                        (sp := topIdx;
                         if topIdx > 0 then
                           let
                             val pIdx = topIdx - 1
                             val pNode = Array.sub (stkNode, pIdx)
                             val pNext = Array.sub (nextArc, Array.sub (stkArc, pIdx))
                           in
                             Array.update (curArc, pNode, pNext);
                             Array.update (stkArc, pIdx, pNext)
                           end
                         else ();
                         dfsLoop ())
                      else
                        let
                          val v = Array.sub (toNode, a)
                          val c = Array.sub (cap, a)
                        in
                          if Array.sub (level, v) = Array.sub (level, u) + 1 andalso c > thresh then
                            (Array.update (stkNode, !sp, v);
                             Array.update (stkArc, !sp, Array.sub (curArc, v));
                             Array.update (stkLim, !sp, Real.min (lim, c));
                             sp := !sp + 1;
                             dfsLoop ())
                          else
                            let val aNext = Array.sub (nextArc, a)
                            in
                              Array.update (curArc, u, aNext);
                              Array.update (stkArc, topIdx, aNext);
                              dfsLoop ()
                            end
                        end
                    end
              in
                dfsLoop ()
              end
            val initScale =
              let
                fun up s = if s * 2.0 <= maxC then up (s * 2.0) else s
                fun down s = if s > maxC andalso s > eps then down (s * 0.5) else s
              in
                if maxC >= 1.0 then up 1.0 else down 1.0
              end
            fun scalePhases s =
              if s <= eps * 2.0 then
                let fun fl () = if bfs eps then (blockingDfs eps; fl ()) else ()
                in fl () end
              else
                let
                  val thresh = s * 0.999999
                  fun pl () = if bfs thresh then (blockingDfs thresh; pl ()) else ()
                in
                  pl ();
                  scalePhases (s * 0.5)
                end
          in
            scalePhases initScale
          end
        else ()

      (* BFS in final residual graph from src *)
      val inSrc = Array.array (n, false)
      val () = Array.update (inSrc, src, true)
      val () = Array.update (q, 0, src)
      val () =
        let
          val tail = ref 1
          fun loop h =
            if h >= !tail then ()
            else
              let
                val u = Array.sub (q, h)
                fun scan a =
                  if a < 0 then ()
                  else
                    let
                      val v = Array.sub (toNode, a)
                      val c = Array.sub (cap, a)
                    in
                      if not (Array.sub (inSrc, v)) andalso c > eps then
                        (Array.update (inSrc, v, true);
                         Array.update (q, !tail, v);
                         tail := !tail + 1)
                      else ();
                      scan (Array.sub (nextArc, a))
                    end
              in
                scan (Array.sub (head, u));
                loop (h + 1)
              end
        in loop 0 end

      val sSideRev = ref []
      val tSideRev = ref []
      val () =
        let
          fun split u =
            if u >= n then ()
            else
              (if GraphCsr.viewHasNode (vw, u) then
                 if Array.sub (inSrc, u) then sSideRev := u :: !sSideRev
                 else tSideRev := u :: !tSideRev
               else ();
               split (u + 1))
        in split 0 end

      val cutEsRev = ref []
      val () =
        let
          fun scanE e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (vw, e) then
                 let
                   val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                   val isDir = GraphCsr.viewEdgeDirected (vw, e)
                   val su = Array.sub (inSrc, u)
                   val sv = Array.sub (inSrc, v)
                 in
                   if (isDir andalso su andalso not sv)
                      orelse (not isDir andalso su <> sv) then
                     cutEsRev := e :: !cutEsRev
                   else ()
                 end
               else ();
               scanE (e + 1))
        in scanE 0 end
    in
      {
        source = src,
        sink = dst,
        cutValue = !flowVal,
        sourceSide = List.rev (!sSideRev),
        sinkSide = List.rev (!tSideRev),
        inSourceSide = Array.vector inSrc,
        cutEdges = List.rev (!cutEsRev)
      }
    end

  (* ---- Stoer-Wagner global minimum cut (sparse coalesced adj + 4-ary max-heap) ---- *)

  fun stoerWagner (vw : GraphCsr.view) : global_cut_result =
    let
      val uvw = GraphCsr.undirectedView vw
      val n = GraphCsr.viewNodeCount uvw
      val m = GraphCsr.viewEdgeCount uvw
      val activeNodes = activeNodesList uvw
      val activeCnt = length activeNodes
      val () =
        if activeCnt < 2 then
          GraphError.fail (GraphError.InvalidArgument,
            "stoerWagner requires at least 2 visible vertices")
        else ()

      val adj = Array.array (n, ([] : (int * real) list))
      val adjLen = Array.array (n, 0)
      val () =
        let
          fun addE e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (uvw, e) then
                 let
                   val w = GraphCsr.viewEdgeWeight (uvw, e)
                   val () = checkNonNegFinite (w, "edge capacity")
                   val (u, v) = GraphCsr.viewEdgeEndpoints (uvw, e)
                 in
                   if u <> v then
                     (Array.update (adj, u, (v, w) :: Array.sub (adj, u));
                      Array.update (adjLen, u, Array.sub (adjLen, u) + 1);
                      Array.update (adj, v, (u, w) :: Array.sub (adj, v));
                      Array.update (adjLen, v, Array.sub (adjLen, v) + 1))
                   else ()
                 end
               else ();
               addE (e + 1))
        in addE 0 end

      val active = Array.array (n, false)
      val merged = Array.array (n, [])
      val mergedLen = Array.array (n, 0)
      val () = List.app (fn u =>
        (Array.update (active, u, true);
         Array.update (merged, u, [u]);
         Array.update (mergedLen, u, 1))) activeNodes

      (* Indexed 4-ary max-heap *)
      val hNodes = Array.array (n, 0)
      val hKeys = Array.array (n, 0.0)
      val hPos = Array.array (n, ~1)
      val hSz = ref 0

      fun hSiftUp i0 =
        let
          val u = Array.sub (hNodes, i0)
          val k = Array.sub (hKeys, i0)
          fun loop i =
            if i = 0 then
              (Array.update (hNodes, 0, u);
               Array.update (hKeys, 0, k);
               Array.update (hPos, u, 0))
            else
              let
                val p = (i - 1) div 4
                val kp = Array.sub (hKeys, p)
              in
                if k > kp then
                  let val up = Array.sub (hNodes, p)
                  in
                    Array.update (hNodes, i, up);
                    Array.update (hKeys, i, kp);
                    Array.update (hPos, up, i);
                    loop p
                  end
                else
                  (Array.update (hNodes, i, u);
                   Array.update (hKeys, i, k);
                   Array.update (hPos, u, i))
              end
        in loop i0 end

      fun hSiftDown i0 =
        let
          val sz = !hSz
          val u = Array.sub (hNodes, i0)
          val k = Array.sub (hKeys, i0)
          fun loop i =
            let val c1 = 4 * i + 1
            in
              if c1 >= sz then
                (Array.update (hNodes, i, u);
                 Array.update (hKeys, i, k);
                 Array.update (hPos, u, i))
              else
                let
                  val lim = Int.min (sz, c1 + 4)
                  fun best (c, bi, bk) =
                    if c >= lim then (bi, bk)
                    else
                      let val kc = Array.sub (hKeys, c)
                      in if kc > bk then best (c + 1, c, kc) else best (c + 1, bi, bk) end
                  val (bi, bk) = best (c1 + 1, c1, Array.sub (hKeys, c1))
                in
                  if bk > k then
                    let val ub = Array.sub (hNodes, bi)
                    in
                      Array.update (hNodes, i, ub);
                      Array.update (hKeys, i, bk);
                      Array.update (hPos, ub, i);
                      loop bi
                    end
                  else
                    (Array.update (hNodes, i, u);
                     Array.update (hKeys, i, k);
                     Array.update (hPos, u, i))
                end
            end
        in loop i0 end

      fun hPushOrIncrease (u, k) =
        let val idx = Array.sub (hPos, u)
        in
          if idx < 0 then
            let val i = !hSz
            in
              hSz := i + 1;
              Array.update (hNodes, i, u);
              Array.update (hKeys, i, k);
              Array.update (hPos, u, i);
              hSiftUp i
            end
          else if k > Array.sub (hKeys, idx) then
            (Array.update (hKeys, idx, k); hSiftUp idx)
          else ()
        end

      fun hPopMax () =
        if !hSz = 0 then NONE
        else
          let
            val u = Array.sub (hNodes, 0)
            val k = Array.sub (hKeys, 0)
            val last = !hSz - 1
          in
            hSz := last;
            Array.update (hPos, u, ~1);
            if last > 0 then
              let
                val uL = Array.sub (hNodes, last)
                val kL = Array.sub (hKeys, last)
              in
                Array.update (hNodes, 0, uL);
                Array.update (hKeys, 0, kL);
                Array.update (hPos, uL, 0);
                hSiftDown 0
              end
            else ();
            SOME (u, k)
          end

      val inA = Array.array (n, false)
      val keyArr = Array.array (n, 0.0)
      val coalesceStamp = Array.array (n, 0)
      val coalesceSum = Array.array (n, 0.0)
      val stampId = ref 0

      fun coalesceAdj (u : int) : unit =
        let
          val () = stampId := !stampId + 1
          val sid = !stampId
          val touched = ref []
          val cnt = ref 0
          val () = List.app (fn (v, w) =>
            if Array.sub (active, v) andalso v <> u then
              if Array.sub (coalesceStamp, v) = sid then
                Array.update (coalesceSum, v, Array.sub (coalesceSum, v) + w)
              else
                (Array.update (coalesceStamp, v, sid);
                 Array.update (coalesceSum, v, w);
                 touched := v :: !touched;
                 cnt := !cnt + 1)
            else ()) (Array.sub (adj, u))
          val rebuilt = List.map (fn v => (v, Array.sub (coalesceSum, v))) (!touched)
        in
          Array.update (adj, u, rebuilt);
          Array.update (adjLen, u, !cnt)
        end

      val bestCut = ref Real.posInf
      val bestSide = ref [hd activeNodes]

      fun phases (remCount : int) : unit =
        if remCount <= 1 orelse !bestCut <= 0.0 then ()
        else
          let
            val () = hSz := 0
            val () = List.app (fn u =>
              if Array.sub (active, u) then
                (Array.update (inA, u, false);
                 Array.update (keyArr, u, 0.0);
                 Array.update (hPos, u, ~1);
                 hPushOrIncrease (u, 0.0))
              else ()) activeNodes

            val prev = ref ~1
            val last = ref ~1
            val lastKey = ref 0.0
            val () =
              let
                fun step () =
                  case hPopMax () of
                    NONE => ()
                  | SOME (u, ku) =>
                      if Array.sub (inA, u) then step ()
                      else
                        (Array.update (inA, u, true);
                         prev := !last;
                         last := u;
                         lastKey := ku;
                         List.app (fn (v, w) =>
                           if Array.sub (active, v) andalso not (Array.sub (inA, v)) then
                             let val nk = Array.sub (keyArr, v) + w
                             in
                               Array.update (keyArr, v, nk);
                               hPushOrIncrease (v, nk)
                             end
                           else ()) (Array.sub (adj, u));
                         step ())
              in step () end

            val s = !prev
            val t = !last
            val cutPhase = !lastKey
          in
            if cutPhase < !bestCut then
              (bestCut := cutPhase;
               bestSide := Array.sub (merged, t))
            else ();
            if s >= 0 andalso t >= 0 andalso !bestCut > 0.0 then
              let
                val ms = Array.sub (merged, s)
                val mt = Array.sub (merged, t)
                val ls = Array.sub (mergedLen, s)
                val lt = Array.sub (mergedLen, t)
              in
                Array.update (active, t, false);
                if lt <= ls then Array.update (merged, s, List.revAppend (mt, ms))
                else Array.update (merged, s, List.revAppend (ms, mt));
                Array.update (mergedLen, s, ls + lt);
                List.app (fn (nbr, w) =>
                  if Array.sub (active, nbr) andalso nbr <> s then
                    let val nl = Array.sub (adjLen, nbr) + 1
                    in
                      Array.update (adj, s, (nbr, w) :: Array.sub (adj, s));
                      Array.update (adjLen, s, Array.sub (adjLen, s) + 1);
                      Array.update (adj, nbr, (s, w) :: Array.sub (adj, nbr));
                      Array.update (adjLen, nbr, nl);
                      if nl > remCount * 2 then coalesceAdj nbr else ()
                    end
                  else ()) (Array.sub (adj, t));
                coalesceAdj s
              end
            else ();
            phases (remCount - 1)
          end

      val () = phases activeCnt

      val inSideAArr = Array.array (n, false)
      val () = List.app (fn u => Array.update (inSideAArr, u, true)) (!bestSide)
      val sideARev = ref []
      val sideBRev = ref []
      val () = List.app (fn u =>
        if Array.sub (inSideAArr, u) then sideARev := u :: !sideARev
        else sideBRev := u :: !sideBRev) activeNodes
      val cutEsRev = ref []
      val () =
        let
          fun scanE e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (uvw, e) then
                 let val (u, v) = GraphCsr.viewEdgeEndpoints (uvw, e)
                 in
                   if Array.sub (inSideAArr, u) <> Array.sub (inSideAArr, v) then
                     cutEsRev := e :: !cutEsRev
                   else ()
                 end
               else ();
               scanE (e + 1))
        in scanE 0 end
    in
      {
        cutValue = !bestCut,
        sideA = List.rev (!sideARev),
        sideB = List.rev (!sideBRev),
        inSideA = Array.vector inSideAArr,
        cutEdges = List.rev (!cutEsRev)
      }
    end

  (* ---- Gomory-Hu tree (Gusfield's algorithm) ---- *)

  fun gomoryHuTree (vw : GraphCsr.view) : gomory_hu_tree =
    let
      val uvw = GraphCsr.undirectedView vw
      val n = GraphCsr.viewNodeCount uvw
      val activeNodes = activeNodesList uvw
      val parentArr = Array.array (n, NONE)
    in
      case activeNodes of
        [] => {nodes = [], treeEdges = [], parent = Array.vector parentArr}
      | [u] => {nodes = [u], treeEdges = [], parent = Array.vector parentArr}
      | r0 :: rest =>
          let
            val () = List.app (fn u => Array.update (parentArr, u, SOME r0)) rest
            val flArr = Array.array (n, 0.0)
            fun gusfield [] = ()
              | gusfield (s :: rem) =
                  let
                    val t = valOf (Array.sub (parentArr, s))
                    val cutRes = minStCut (uvw, s, t)
                    val inS = #inSourceSide cutRes
                    val cVal = #cutValue cutRes
                    val () = Array.update (flArr, s, cVal)
                    val () = List.app (fn j =>
                      if j <> s andalso j <> t
                         andalso Array.sub (parentArr, j) = SOME t
                         andalso Vector.sub (inS, j)
                      then Array.update (parentArr, j, SOME s)
                      else ()) activeNodes
                    val () =
                      case Array.sub (parentArr, t) of
                        SOME pt =>
                          if Vector.sub (inS, pt) then
                            (Array.update (parentArr, s, SOME pt);
                             Array.update (parentArr, t, SOME s);
                             Array.update (flArr, s, Array.sub (flArr, t));
                             Array.update (flArr, t, cVal))
                          else ()
                      | NONE => ()
                  in
                    gusfield rem
                  end
            val () = gusfield rest
            val treeEdges =
              List.foldr (fn (u, acc) =>
                case Array.sub (parentArr, u) of
                  SOME p => {u = u, v = p, cutValue = Array.sub (flArr, u)} :: acc
                | NONE => acc) [] activeNodes
          in
            {
              nodes = activeNodes,
              treeEdges = treeEdges,
              parent = Array.vector parentArr
            }
          end
    end

  fun gomoryHuMaxFlow (tree : gomory_hu_tree, u : node_id, v : node_id) : real =
    let
      val pVec = #parent tree
      val n = Vector.length pVec
      val () =
        if u < 0 orelse u >= n then
          GraphError.fail (GraphError.InvalidNode, "gomoryHuMaxFlow node u out of range")
        else if v < 0 orelse v >= n then
          GraphError.fail (GraphError.InvalidNode, "gomoryHuMaxFlow node v out of range")
        else ()
      val inNodes = List.exists (fn x => x = u) (#nodes tree)
                    andalso List.exists (fn x => x = v) (#nodes tree)
      val () =
        if not inNodes then
          GraphError.fail (GraphError.InvalidNode, "vertex not present in Gomory-Hu tree")
        else ()
    in
      if u = v then 0.0
      else
        let
          val adj = Array.array (n, ([] : (node_id * real) list))
          val () = List.app (fn {u = a, v = b, cutValue = w} =>
            (Array.update (adj, a, (b, w) :: Array.sub (adj, a));
             Array.update (adj, b, (a, w) :: Array.sub (adj, b)))) (#treeEdges tree)
          val vis = Array.array (n, false)
          val q = DynArray.new (n, 0)
          val minOnPath = Array.array (n, Real.posInf)
          val () = (Array.update (vis, u, true); DynArray.push (q, u))
          fun bfs i =
            if i >= DynArray.length q then NONE
            else
              let
                val x = DynArray.sub (q, i)
                val mx = Array.sub (minOnPath, x)
              in
                if x = v then SOME mx
                else
                  (List.app (fn (y, w) =>
                    if not (Array.sub (vis, y)) then
                      (Array.update (vis, y, true);
                       Array.update (minOnPath, y, Real.min (mx, w));
                       DynArray.push (q, y))
                    else ()) (Array.sub (adj, x));
                   bfs (i + 1))
              end
        in
          case bfs 0 of
            SOME ans => ans
          | NONE => GraphError.fail (GraphError.InvalidArgument, "disconnected Gomory-Hu tree")
        end
    end

  (* ---- Shared MCF specification validation ---- *)

  fun validateMcfSpec (spec : mcf_spec)
      : {
          n : int, m : int, activeNodes : node_id list, activeCnt : int,
          visEdges : edge_id vector, lowerArr : real array, capArr : real array,
          costArr : real array, supplyArr : real array, balanced : bool
        } =
    let
      val vw = #graph spec
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val supply = #supply spec
      val capacity = #capacity spec
      val cost = #cost spec
      val () =
        if Vector.length supply <> n then
          GraphError.fail (GraphError.InvalidArgument, "supply vector length mismatch")
        else if Vector.length capacity <> m then
          GraphError.fail (GraphError.InvalidArgument, "capacity vector length mismatch")
        else if Vector.length cost <> m then
          GraphError.fail (GraphError.InvalidArgument, "cost vector length mismatch")
        else ()
      val () =
        case #lower spec of
          NONE => ()
        | SOME l =>
            if Vector.length l <> m then
              GraphError.fail (GraphError.InvalidArgument, "lower bound vector length mismatch")
            else ()
      val activeNodes = activeNodesList vw
      val activeCnt = length activeNodes
      val supplyArr = Array.array (n, 0.0)
      val sumSup = ref 0.0
      val sumAbs = ref 0.0
      val () = List.app (fn u =>
        let val s = Vector.sub (supply, u)
        in
          if not (Real.isFinite s) then
            GraphError.fail (GraphError.InvalidArgument, "non-finite node supply")
          else ();
          Array.update (supplyArr, u, s);
          sumSup := !sumSup + s;
          sumAbs := !sumAbs + Real.abs s
        end) activeNodes
      val balanced =
        if !sumAbs <= 0.0 then true
        else Real.abs (!sumSup) <= 1.0e~9 * !sumAbs

      val visDyn = DynArray.new (Int.max (16, m), 0)
      val lowerArr = Array.array (m, 0.0)
      val capArr = Array.array (m, 0.0)
      val costArr = Array.array (m, 0.0)
      val () =
        let
          fun scan e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (vw, e) then
                 let
                   val () =
                     if not (GraphCsr.viewEdgeDirected (vw, e)) then
                       GraphError.fail (GraphError.InvalidArgument,
                         "min-cost flow requires directed edges")
                     else ()
                   val lo =
                     case #lower spec of
                       NONE => 0.0
                     | SOME lv => Vector.sub (lv, e)
                   val hi = Vector.sub (capacity, e)
                   val c = Vector.sub (cost, e)
                 in
                   if not (Real.isFinite lo) then
                     GraphError.fail (GraphError.InvalidArgument, "non-finite lower bound")
                   else if Real.isNan hi orelse Real.== (hi, Real.negInf) then
                     GraphError.fail (GraphError.InvalidArgument, "invalid edge upper capacity")
                   else if hi < lo then
                     GraphError.fail (GraphError.InvalidArgument, "edge upper capacity < lower bound")
                   else if not (Real.isFinite c) then
                     GraphError.fail (GraphError.InvalidArgument, "non-finite edge cost")
                   else ();
                   Array.update (lowerArr, e, lo);
                   Array.update (capArr, e, hi - lo);
                   Array.update (costArr, e, c);
                   DynArray.push (visDyn, e)
                 end
               else ();
               scan (e + 1))
        in scan 0 end
    in
      {
        n = n, m = m, activeNodes = activeNodes, activeCnt = activeCnt,
        visEdges = DynArray.toVector visDyn,
        lowerArr = lowerArr, capArr = capArr, costArr = costArr,
        supplyArr = supplyArr, balanced = balanced
      }
    end

  (* ---- Successive Shortest Path (SSP) with Johnson potentials ---- *)

  fun minCostFlowSsp (spec : mcf_spec) : mcf_result =
    let
      val vw = #graph spec
      val {n, m, activeNodes, activeCnt, visEdges, lowerArr, capArr, costArr, supplyArr, balanced} =
        validateMcfSpec spec
    in
      if not balanced then
        {
          status = McfInfeasible,
          totalCost = 0.0,
          edgeFlows = Vector.tabulate (m, fn _ => 0.0),
          potentials = Vector.tabulate (n, fn _ => 0.0)
        }
      else if activeCnt = 0 then
        {
          status = McfOptimal,
          totalCost = 0.0,
          edgeFlows = Vector.tabulate (m, fn _ => 0.0),
          potentials = Vector.tabulate (n, fn _ => 0.0)
        }
      else
        let
          val k = Vector.length visEdges
          val numArcs = 2 * k
          val head = Array.array (n, ~1)
          val toNode = Array.array (numArcs, 0)
          val nextArc = Array.array (numArcs, ~1)
          val rCap = Array.array (numArcs, 0.0)
          val rCost = Array.array (numArcs, 0.0)
          val edgeFwd = Array.array (m, ~1)
          val maxScaleRef = ref 0.0
          val maxCostRef = ref 0.0

          val () =
            let
              fun addE i =
                if i >= k then ()
                else
                  let
                    val e = Vector.sub (visEdges, i)
                    val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                    val lo = Array.sub (lowerArr, e)
                    val c' = Array.sub (capArr, e)
                    val w = Array.sub (costArr, e)
                    val aFwd = 2 * i
                    val aRev = aFwd + 1
                  in
                    (* Shift by lower bound lo *)
                    if Real.abs lo > 0.0 then
                      (Array.update (supplyArr, u, Array.sub (supplyArr, u) - lo);
                       Array.update (supplyArr, v, Array.sub (supplyArr, v) + lo);
                       if Real.abs lo > !maxScaleRef then maxScaleRef := Real.abs lo else ())
                    else ();
                    if Real.isFinite c' andalso c' > !maxScaleRef then maxScaleRef := c' else ();
                    if Real.abs w > !maxCostRef then maxCostRef := Real.abs w else ();
                    Array.update (edgeFwd, e, aFwd);
                    Array.update (toNode, aFwd, v);
                    Array.update (nextArc, aFwd, Array.sub (head, u));
                    Array.update (head, u, aFwd);
                    Array.update (rCap, aFwd, c');
                    Array.update (rCost, aFwd, w);

                    Array.update (toNode, aRev, u);
                    Array.update (nextArc, aRev, Array.sub (head, v));
                    Array.update (head, v, aRev);
                    Array.update (rCap, aRev, 0.0);
                    Array.update (rCost, aRev, ~w);
                    addE (i + 1)
                  end
            in addE 0 end

          val () = List.app (fn u =>
            let val sa = Real.abs (Array.sub (supplyArr, u))
            in if sa > !maxScaleRef then maxScaleRef := sa else () end) activeNodes

          val epsCost = ref (if !maxCostRef <= 0.0 then 1.0e~12 else 1.0e~11 * !maxCostRef)
          val epsFlow = if !maxScaleRef <= 0.0 then 1.0e~12 else 1.0e~12 * !maxScaleRef
          val pi = Array.array (n, 0.0)

          (* Saturate finite-capacity negative-cost arcs first (for self-loops or regular edges) *)
          val () =
            let
              fun sat i =
                if i >= k then ()
                else
                  let
                    val e = Vector.sub (visEdges, i)
                    val aFwd = 2 * i
                    val aRev = aFwd + 1
                    val c' = Array.sub (rCap, aFwd)
                    val w = Array.sub (rCost, aFwd)
                    val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                  in
                    if w < 0.0 andalso Real.isFinite c' andalso c' > epsFlow then
                      (Array.update (rCap, aFwd, 0.0);
                       Array.update (rCap, aRev, c');
                       Array.update (supplyArr, u, Array.sub (supplyArr, u) - c');
                       Array.update (supplyArr, v, Array.sub (supplyArr, v) + c'))
                    else ();
                    sat (i + 1)
                  end
            in sat 0 end

          (* Check if any residual arc still has negative cost (happens only if infinite-cap negative arc exists) *)
          val hasNegResidual =
            let
              fun chk a =
                if a >= numArcs then false
                else if Array.sub (rCap, a) > epsFlow andalso Array.sub (rCost, a) < ~(!epsCost) then true
                else chk (a + 1)
            in chk 0 end

          val unboundedRef = ref false
          val () =
            if hasNegResidual then
              (* Run Bellman-Ford from virtual super-source, cancelling bounded residual negative cycles
                 until either an all-infinite-capacity negative cycle is found or potentials converge *)
              let
                val pArcBF = Array.array (n, ~1)
                val pNodeBF = Array.array (n, ~1)
                val cycStamp = Array.array (n, 0)
                val stampId = ref 0

                fun bfStep () : int option =
                  let val lastV = ref NONE
                  in
                    List.app (fn u =>
                      let
                        val pu = Array.sub (pi, u)
                        fun scan a =
                          if a < 0 then ()
                          else
                            (if Array.sub (rCap, a) > epsFlow then
                               let
                                 val v = Array.sub (toNode, a)
                                 val np = pu + Array.sub (rCost, a)
                               in
                                 if np < Array.sub (pi, v) - !epsCost then
                                   (Array.update (pi, v, np);
                                    Array.update (pArcBF, v, a);
                                    Array.update (pNodeBF, v, u);
                                    lastV := SOME v)
                                 else ()
                               end
                             else ();
                             scan (Array.sub (nextArc, a)))
                      in scan (Array.sub (head, u)) end) activeNodes;
                    !lastV
                  end

                fun runRounds r =
                  if r <= 0 then true
                  else
                    case bfStep () of
                      NONE => false
                    | SOME _ => runRounds (r - 1)

                fun cancelLoop () =
                  let
                    val () = List.app (fn u =>
                      (Array.update (pi, u, 0.0);
                       Array.update (pArcBF, u, ~1);
                       Array.update (pNodeBF, u, ~1))) activeNodes
                  in
                    if not (runRounds activeCnt) then ()
                    else
                      case bfStep () of
                        NONE => ()
                      | SOME startV =>
                          let
                            val () = stampId := !stampId + 1
                            val sid = !stampId
                            fun findCycleStart x =
                              if x < 0 then NONE
                              else if Array.sub (cycStamp, x) = sid then SOME x
                              else
                                (Array.update (cycStamp, x, sid);
                                 findCycleStart (Array.sub (pNodeBF, x)))
                          in
                            case findCycleStart startV of
                              NONE => ()
                            | SOME cycHead =>
                                let
                                  fun collectCyc (cur, accArcs, bottle) =
                                    let
                                      val a = Array.sub (pArcBF, cur)
                                      val prev = Array.sub (pNodeBF, cur)
                                      val b' = Real.min (bottle, Array.sub (rCap, a))
                                      val arcs' = a :: accArcs
                                    in
                                      if prev = cycHead then (arcs', b')
                                      else collectCyc (prev, arcs', b')
                                    end
                                  val (cycArcs, bottle) = collectCyc (cycHead, [], Real.posInf)
                                in
                                  if not (Real.isFinite bottle) then
                                    unboundedRef := true
                                  else
                                    (List.app (fn a =>
                                       let val r = revOf a
                                       in
                                         if Real.isFinite (Array.sub (rCap, a)) then
                                           Array.update (rCap, a, Array.sub (rCap, a) - bottle)
                                         else ();
                                         if Real.isFinite (Array.sub (rCap, r)) then
                                           Array.update (rCap, r, Array.sub (rCap, r) + bottle)
                                         else ()
                                       end) cycArcs;
                                     cancelLoop ())
                                end
                          end
                  end
              in
                cancelLoop ()
              end
            else ()

          (* 4-ary indexed heap for Dijkstra *)
          val hNodes = Array.array (n, 0)
          val hKeys = Array.array (n, 0.0)
          val hPos = Array.array (n, ~1)
          val hSz = ref 0

          fun hSiftUp i0 =
            let
              val u = Array.sub (hNodes, i0)
              val k = Array.sub (hKeys, i0)
              fun loop i =
                if i = 0 then
                  (Array.update (hNodes, 0, u);
                   Array.update (hKeys, 0, k);
                   Array.update (hPos, u, 0))
                else
                  let
                    val p = (i - 1) div 4
                    val kp = Array.sub (hKeys, p)
                  in
                    if k < kp then
                      let val up = Array.sub (hNodes, p)
                      in
                        Array.update (hNodes, i, up);
                        Array.update (hKeys, i, kp);
                        Array.update (hPos, up, i);
                        loop p
                      end
                    else
                      (Array.update (hNodes, i, u);
                       Array.update (hKeys, i, k);
                       Array.update (hPos, u, i))
                  end
            in loop i0 end

          fun hSiftDown i0 =
            let
              val sz = !hSz
              val u = Array.sub (hNodes, i0)
              val k = Array.sub (hKeys, i0)
              fun loop i =
                let val c1 = 4 * i + 1
                in
                  if c1 >= sz then
                    (Array.update (hNodes, i, u);
                     Array.update (hKeys, i, k);
                     Array.update (hPos, u, i))
                  else
                    let
                      val lim = Int.min (sz, c1 + 4)
                      fun best (c, bi, bk) =
                        if c >= lim then (bi, bk)
                        else
                          let val kc = Array.sub (hKeys, c)
                          in if kc < bk then best (c + 1, c, kc) else best (c + 1, bi, bk) end
                      val (bi, bk) = best (c1 + 1, c1, Array.sub (hKeys, c1))
                    in
                      if bk < k then
                        let val ub = Array.sub (hNodes, bi)
                        in
                          Array.update (hNodes, i, ub);
                          Array.update (hKeys, i, bk);
                          Array.update (hPos, ub, i);
                          loop bi
                        end
                      else
                        (Array.update (hNodes, i, u);
                         Array.update (hKeys, i, k);
                         Array.update (hPos, u, i))
                    end
                end
            in loop i0 end

          fun hPushOrDec (u, k) =
            let val idx = Array.sub (hPos, u)
            in
              if idx < 0 then
                let val i = !hSz
                in
                  hSz := i + 1;
                  Array.update (hNodes, i, u);
                  Array.update (hKeys, i, k);
                  Array.update (hPos, u, i);
                  hSiftUp i
                end
              else if k < Array.sub (hKeys, idx) then
                (Array.update (hKeys, idx, k); hSiftUp idx)
              else ()
            end

          fun hPopMin () =
            if !hSz = 0 then NONE
            else
              let
                val u = Array.sub (hNodes, 0)
                val k = Array.sub (hKeys, 0)
                val last = !hSz - 1
              in
                hSz := last;
                Array.update (hPos, u, ~1);
                if last > 0 then
                  let
                    val uL = Array.sub (hNodes, last)
                    val kL = Array.sub (hKeys, last)
                  in
                    Array.update (hNodes, 0, uL);
                    Array.update (hKeys, 0, kL);
                    Array.update (hPos, uL, 0);
                    hSiftDown 0
                  end
                else ();
                SOME (u, k)
              end

          val dist = Array.array (n, Real.posInf)
          val pNode = Array.array (n, ~1)
          val pArc = Array.array (n, ~1)
          val settledList = DynArray.new (Int.max (16, activeCnt), 0)

          fun augmentFrom (s : node_id) : bool =
            let
              val () = hSz := 0
              val () = DynArray.clear settledList
              val () = List.app (fn u =>
                (Array.update (dist, u, Real.posInf);
                 Array.update (pNode, u, ~1);
                 Array.update (pArc, u, ~1);
                 Array.update (hPos, u, ~1))) activeNodes
              val () = Array.update (dist, s, 0.0)
              val () = hPushOrDec (s, 0.0)
              val foundSink = ref ~1
              val sinkDist = ref 0.0

              fun dijkLoop () =
                case hPopMin () of
                  NONE => ()
                | SOME (u, du) =>
                    if du > Array.sub (dist, u) then dijkLoop ()
                    else
                      (DynArray.push (settledList, u);
                       if Array.sub (supplyArr, u) < ~epsFlow then
                         (foundSink := u; sinkDist := du)
                       else
                         let
                           val piU = Array.sub (pi, u)
                           fun scan a =
                             if a < 0 then ()
                             else
                               (if Array.sub (rCap, a) > epsFlow then
                                  let
                                    val v = Array.sub (toNode, a)
                                    val rc = Real.max (0.0,
                                      Array.sub (rCost, a) + piU - Array.sub (pi, v))
                                    val nd = du + rc
                                  in
                                    if nd < Array.sub (dist, v) then
                                      (Array.update (dist, v, nd);
                                       Array.update (pNode, v, u);
                                       Array.update (pArc, v, a);
                                       hPushOrDec (v, nd))
                                    else ()
                                  end
                                else ();
                                scan (Array.sub (nextArc, a)))
                         in
                           scan (Array.sub (head, u));
                           dijkLoop ()
                         end)
              val () = dijkLoop ()
            in
              if !foundSink < 0 then false
              else
                let
                  val t = !foundSink
                  val dt = !sinkDist
                  (* Update potentials cleanly preserving non-negativity across all arcs *)
                  val slen = DynArray.length settledList
                  val () =
                    let
                      fun upd i =
                        if i >= slen then ()
                        else
                          let val u = DynArray.sub (settledList, i)
                          in
                            Array.update (pi, u, Array.sub (pi, u) + Array.sub (dist, u) - dt);
                            upd (i + 1)
                          end
                    in upd 0 end

                  fun findBottle (v, b) =
                    if v = s then b
                    else
                      let
                        val a = Array.sub (pArc, v)
                        val u = Array.sub (pNode, v)
                      in
                        findBottle (u, Real.min (b, Array.sub (rCap, a)))
                      end
                  val delta = Real.min (Array.sub (supplyArr, s),
                                Real.min (~(Array.sub (supplyArr, t)), findBottle (t, Real.posInf)))
                  fun aug v =
                    if v = s then ()
                    else
                      let
                        val a = Array.sub (pArc, v)
                        val r = revOf a
                        val u = Array.sub (pNode, v)
                      in
                        if Real.isFinite (Array.sub (rCap, a)) then
                          Array.update (rCap, a, Array.sub (rCap, a) - delta)
                        else ();
                        if Real.isFinite (Array.sub (rCap, r)) then
                          Array.update (rCap, r, Array.sub (rCap, r) + delta)
                        else ();
                        aug u
                      end
                in
                  aug t;
                  Array.update (supplyArr, s, Array.sub (supplyArr, s) - delta);
                  Array.update (supplyArr, t, Array.sub (supplyArr, t) + delta);
                  true
                end
            end

          fun isResidualFeasible () : bool =
            let
              val totalPos = ref 0.0
              val () = List.app (fn u =>
                let val s = Array.sub (supplyArr, u)
                in if s > epsFlow then totalPos := !totalPos + s else () end) activeNodes
              val tp = !totalPos
            in
              if tp <= epsFlow then
                not (List.exists (fn u => Real.abs (Array.sub (supplyArr, u)) > epsFlow) activeNodes)
              else
                let
                  val sNode = n
                  val tNode = n + 1
                  val infCap = tp + 1.0
                  val edgeSpecs = DynArray.new (Int.max (16, numArcs + activeCnt), {
                    src = 0, dst = 0, weight = 0.0, directed = true
                  })
                  val () = List.app (fn u =>
                    let val s = Array.sub (supplyArr, u)
                    in
                      if s > epsFlow then
                        DynArray.push (edgeSpecs, {src = sNode, dst = u, weight = s, directed = true})
                      else if s < ~epsFlow then
                        DynArray.push (edgeSpecs, {src = u, dst = tNode, weight = ~s, directed = true})
                      else ()
                    end) activeNodes
                  val () = List.app (fn u =>
                    let
                      fun scan a =
                        if a < 0 then ()
                        else
                          (let val c = Array.sub (rCap, a)
                           in
                             if c > epsFlow then
                               let
                                 val v = Array.sub (toNode, a)
                                 val cw = if Real.isFinite c then c else infCap
                               in
                                 if u <> v then
                                   DynArray.push (edgeSpecs, {src = u, dst = v, weight = cw, directed = true})
                                 else ()
                               end
                             else ()
                           end;
                           scan (Array.sub (nextArc, a)))
                    in scan (Array.sub (head, u)) end) activeNodes
                  val fCsr = GraphCsr.fromEdges {
                    direction = GraphCsr.Directed,
                    nodeCount = n + 2,
                    edges = DynArray.toList edgeSpecs
                  }
                  val mf = #maxFlow (dinic (GraphCsr.fullView fCsr, sNode, tNode))
                  val tol = Real.max (epsFlow, 1.0e~9 * tp)
                in
                  mf >= tp - tol
                end
            end

          val feasibleRef = ref true
          val () =
            if not (!unboundedRef) then
              List.app (fn s =>
                let
                  fun drain () =
                    if !feasibleRef andalso Array.sub (supplyArr, s) > epsFlow then
                      if augmentFrom s then drain ()
                      else feasibleRef := false
                    else ()
                in drain () end) activeNodes
            else ()
        in
          if !unboundedRef then
            if isResidualFeasible () then
              {
                status = McfUnbounded,
                totalCost = Real.negInf,
                edgeFlows = Vector.tabulate (m, fn _ => 0.0),
                potentials = Vector.tabulate (n, fn _ => 0.0)
              }
            else
              {
                status = McfInfeasible,
                totalCost = 0.0,
                edgeFlows = Vector.tabulate (m, fn _ => 0.0),
                potentials = Vector.tabulate (n, fn _ => 0.0)
              }
          else
            let
              val leftover =
                not (!feasibleRef) orelse
                List.exists (fn u => Real.abs (Array.sub (supplyArr, u)) > epsFlow) activeNodes
            in
              if leftover then
                {
                  status = McfInfeasible,
                  totalCost = 0.0,
                  edgeFlows = Vector.tabulate (m, fn _ => 0.0),
                  potentials = Vector.tabulate (n, fn _ => 0.0)
                }
              else
                let
                  val flows = Array.array (m, 0.0)
                  val totalC = ref 0.0
                  val () =
                    let
                      fun collect i =
                        if i >= k then ()
                        else
                          let
                            val e = Vector.sub (visEdges, i)
                            val aRev = 2 * i + 1
                            val f = Array.sub (lowerArr, e) + Array.sub (rCap, aRev)
                          in
                            Array.update (flows, e, f);
                            totalC := !totalC + f * Array.sub (costArr, e);
                            collect (i + 1)
                          end
                    in collect 0 end
                in
                  {
                    status = McfOptimal,
                    totalCost = !totalC,
                    edgeFlows = Array.vector flows,
                    potentials = Array.vector pi
                  }
                end
            end
        end
    end

  (* ---- Two-Phase Network Simplex with candidate-list block pivoting ---- *)

  fun networkSimplex (spec : mcf_spec) : mcf_result =
    let
      val vw = #graph spec
      val {n, m, activeNodes, activeCnt, visEdges, lowerArr, capArr, costArr, supplyArr, balanced} =
        validateMcfSpec spec
    in
      if not balanced then
        {
          status = McfInfeasible,
          totalCost = 0.0,
          edgeFlows = Vector.tabulate (m, fn _ => 0.0),
          potentials = Vector.tabulate (n, fn _ => 0.0)
        }
      else if activeCnt = 0 then
        {
          status = McfOptimal,
          totalCost = 0.0,
          edgeFlows = Vector.tabulate (m, fn _ => 0.0),
          potentials = Vector.tabulate (n, fn _ => 0.0)
        }
      else
        let
          val k = Vector.length visEdges
          val nodeToDense = Array.array (n, ~1)
          val denseToNode = Array.array (activeCnt, 0)
          val () =
            let
              fun fill (i, []) = ()
                | fill (i, u :: us) =
                    (Array.update (nodeToDense, u, i);
                     Array.update (denseToNode, i, u);
                     fill (i + 1, us))
            in fill (0, activeNodes) end

          val bigN = activeCnt + 1
          val root = activeCnt
          val numArcs = k + activeCnt

          val arcSrc = Array.array (numArcs, 0)
          val arcDst = Array.array (numArcs, 0)
          val arcCap = Array.array (numArcs, 0.0)
          val arcRealCost = Array.array (numArcs, 0.0)
          val arcCost = Array.array (numArcs, 0.0)
          val arcFlow = Array.array (numArcs, 0.0)
          val arcState = Array.array (numArcs, 0) (* 0=LOWER, 1=TREE, 2=UPPER *)

          val maxCapRef = ref 0.0
          val maxCostRef = ref 0.0

          val () =
            let
              fun loadReal i =
                if i >= k then ()
                else
                  let
                    val e = Vector.sub (visEdges, i)
                    val (u0, v0) = GraphCsr.viewEdgeEndpoints (vw, e)
                    val du = Array.sub (nodeToDense, u0)
                    val dv = Array.sub (nodeToDense, v0)
                    val lo = Array.sub (lowerArr, e)
                    val c' = Array.sub (capArr, e)
                    val w = Array.sub (costArr, e)
                  in
                    if Real.abs lo > 0.0 then
                      (Array.update (supplyArr, u0, Array.sub (supplyArr, u0) - lo);
                       Array.update (supplyArr, v0, Array.sub (supplyArr, v0) + lo);
                       if Real.abs lo > !maxCapRef then maxCapRef := Real.abs lo else ())
                    else ();
                    if Real.isFinite c' andalso c' > !maxCapRef then maxCapRef := c' else ();
                    if Real.abs w > !maxCostRef then maxCostRef := Real.abs w else ();
                    Array.update (arcSrc, i, du);
                    Array.update (arcDst, i, dv);
                    Array.update (arcCap, i, c');
                    Array.update (arcRealCost, i, w);
                    Array.update (arcCost, i, 0.0); (* Phase I cost = 0 *)
                    Array.update (arcFlow, i, 0.0);
                    Array.update (arcState, i, 0);
                    loadReal (i + 1)
                  end
            in loadReal 0 end

          (* Tree arrays over 0 .. bigN - 1 *)
          val parent = Array.array (bigN, ~1)
          val predArc = Array.array (bigN, ~1)
          val predUp = Array.array (bigN, true) (* true if predArc goes u -> parent[u] *)
          val thread = Array.array (bigN, 0)
          val revThread = Array.array (bigN, 0)
          val subSize = Array.array (bigN, 1)
          val depth = Array.array (bigN, 1)
          val pi = Array.array (bigN, 0.0)

          val () =
            let
              fun initArt i =
                if i >= activeCnt then ()
                else
                  let
                    val u0 = Array.sub (denseToNode, i)
                    val s = Array.sub (supplyArr, u0)
                    val aIdx = k + i
                    val up = s >= 0.0
                    val fl = if up then s else ~s
                  in
                    if fl > !maxCapRef then maxCapRef := fl else ();
                    if up then
                      (Array.update (arcSrc, aIdx, i);
                       Array.update (arcDst, aIdx, root);
                       Array.update (pi, i, ~1.0))
                    else
                      (Array.update (arcSrc, aIdx, root);
                       Array.update (arcDst, aIdx, i);
                       Array.update (pi, i, 1.0));
                    Array.update (arcCap, aIdx, Real.posInf);
                    Array.update (arcRealCost, aIdx, 0.0);
                    Array.update (arcCost, aIdx, 1.0);
                    Array.update (arcFlow, aIdx, fl);
                    Array.update (arcState, aIdx, 1);

                    Array.update (parent, i, root);
                    Array.update (predArc, i, aIdx);
                    Array.update (predUp, i, up);
                    Array.update (subSize, i, 1);
                    Array.update (depth, i, 1);
                    Array.update (thread, i, if i + 1 < activeCnt then i + 1 else root);
                    Array.update (revThread, i, if i = 0 then root else i - 1);
                    initArt (i + 1)
                  end
            in
              Array.update (parent, root, ~1);
              Array.update (predArc, root, ~1);
              Array.update (subSize, root, bigN);
              Array.update (depth, root, 0);
              Array.update (pi, root, 0.0);
              Array.update (thread, root, 0);
              Array.update (revThread, root, activeCnt - 1);
              initArt 0
            end

          val epsFlow = if !maxCapRef <= 0.0 then 1.0e~12 else 1.0e~12 * !maxCapRef

          fun reducedCost (a : int) : real =
            Array.sub (arcCost, a)
            + Array.sub (pi, Array.sub (arcSrc, a))
            - Array.sub (pi, Array.sub (arcDst, a))

          fun lca (u0 : int, v0 : int) : int =
            let
              fun liftU (u, du, dv) =
                if du > dv then liftU (Array.sub (parent, u), du - 1, dv)
                else u
              fun liftV (v, du, dv) =
                if dv > du then liftV (Array.sub (parent, v), du, dv - 1)
                else v
              val du0 = Array.sub (depth, u0)
              val dv0 = Array.sub (depth, v0)
              val u1 = liftU (u0, du0, dv0)
              val v1 = liftV (v0, du0, dv0)
              fun together (u, v) =
                if u = v then u
                else together (Array.sub (parent, u), Array.sub (parent, v))
            in
              together (u1, v1)
            end

          (* Recompute potentials & depths across whole tree along thread starting at root *)
          fun recomputePiAndDepth () : unit =
            let
              val () = Array.update (pi, root, 0.0)
              val () = Array.update (depth, root, 0)
              fun walk x =
                if x = root then ()
                else
                  let
                    val p = Array.sub (parent, x)
                    val a = Array.sub (predArc, x)
                    val c = Array.sub (arcCost, a)
                  in
                    Array.update (depth, x, Array.sub (depth, p) + 1);
                    if Array.sub (predUp, x) then
                      (* arc is x -> p, so c + pi[x] - pi[p] = 0 => pi[x] = pi[p] - c *)
                      Array.update (pi, x, Array.sub (pi, p) - c)
                    else
                      (* arc is p -> x, so c + pi[p] - pi[x] = 0 => pi[x] = pi[p] + c *)
                      Array.update (pi, x, Array.sub (pi, p) + c);
                    walk (Array.sub (thread, x))
                  end
            in
              walk (Array.sub (thread, root))
            end

          (* Update thread, parent, subSize, depth, pi when pivoting out leaveNode and adding eIn *)
          fun updateTree (eIn : int, attachInSubtree : int, attachOutside : int,
                          leaveNode : int, leaveArc : int, apex : int,
                          rcIn : real, dirIn : int) : unit =
            let
              (* Find last node in preorder of subtree rooted at leaveNode *)
              val szLeave = Array.sub (subSize, leaveNode)
              fun kthThread (x, rem) =
                if rem <= 1 then x
                else kthThread (Array.sub (thread, x), rem - 1)
              val lastSub = kthThread (leaveNode, szLeave)
              val beforeSub = Array.sub (revThread, leaveNode)
              val afterSub = Array.sub (thread, lastSub)

              (* Splice out leaveNode's subtree from circular thread list *)
              val () =
                (Array.update (thread, beforeSub, afterSub);
                 Array.update (revThread, afterSub, beforeSub))

              (* Update subSize along old path from parent[leaveNode] up to root *)
              fun decSubSize x =
                if x < 0 then ()
                else
                  (Array.update (subSize, x, Array.sub (subSize, x) - szLeave);
                   decSubSize (Array.sub (parent, x)))
              val () = decSubSize (Array.sub (parent, leaveNode))

              (* Reverse parent pointers & collect blocks along path attachInSubtree -> leaveNode *)
              (* Each node x on path (from attachInSubtree up to leaveNode) becomes root of its
                 side-branches! Let's re-thread cleanly along the reversed spine:
                 For each spine node w from attachInSubtree up to leaveNode:
                 its remaining children (other than the spine child below w) keep their thread order,
                 so splicing each spine segment right after its new parent keeps preorder exact! *)
              val spineNodes = DynArray.new (32, 0)
              val spineOrigParent = DynArray.new (32, ~1)
              val spineOrigArc = DynArray.new (32, ~1)
              val spineOrigUp = DynArray.new (32, true)
              val () =
                let
                  fun collect x =
                    (DynArray.push (spineNodes, x);
                     DynArray.push (spineOrigParent, Array.sub (parent, x));
                     DynArray.push (spineOrigArc, Array.sub (predArc, x));
                     DynArray.push (spineOrigUp, Array.sub (predUp, x));
                     if x = leaveNode then ()
                     else collect (Array.sub (parent, x)))
                in collect attachInSubtree end
              val sLen = DynArray.length spineNodes

              (* Recompute subSize for spine nodes and splice reversed spine into attachOutside *)
              (* First compute new subSize on spine: old subSize of w minus old subSize of spine child *)
              val spineSubSizes = Array.array (sLen, 0)
              val () =
                let
                  fun comp i =
                    if i >= sLen then ()
                    else
                      let
                        val w = DynArray.sub (spineNodes, i)
                        val oldW = Array.sub (subSize, w)
                        val childOld =
                          if i = 0 then 0
                          else Array.sub (subSize, DynArray.sub (spineNodes, i - 1))
                      in
                        Array.update (spineSubSizes, i, oldW - childOld);
                        comp (i + 1)
                      end
                in comp 0 end

              (* Set new parent, predArc, predUp, subSize on spine nodes *)
              val newInUp = (Array.sub (arcSrc, eIn) = attachInSubtree)
              val () =
                (Array.update (parent, attachInSubtree, attachOutside);
                 Array.update (predArc, attachInSubtree, eIn);
                 Array.update (predUp, attachInSubtree, newInUp);
                 Array.update (arcState, eIn, 1))
              val () =
                let
                  fun revLinks i =
                    if i >= sLen then ()
                    else
                      let
                        val w = DynArray.sub (spineNodes, i)
                        val prevW = DynArray.sub (spineNodes, i - 1)
                        val origArcPrev = DynArray.sub (spineOrigArc, i - 1)
                        val origUpPrev = DynArray.sub (spineOrigUp, i - 1)
                      in
                        Array.update (parent, w, prevW);
                        Array.update (predArc, w, origArcPrev);
                        Array.update (predUp, w, not origUpPrev);
                        revLinks (i + 1)
                      end
                in revLinks 1 end

              (* Update cumulative subSizes from leaveNode down to attachInSubtree, then up to root *)
              val () =
                let
                  fun updSpine (i, acc) =
                    if i < 0 then ()
                    else
                      let
                        val w = DynArray.sub (spineNodes, i)
                        val ns = acc + Array.sub (spineSubSizes, i)
                      in
                        Array.update (subSize, w, ns);
                        updSpine (i - 1, ns)
                      end
                in updSpine (sLen - 1, 0) end
              val () =
                let
                  fun incAnc x =
                    if x < 0 then ()
                    else
                      (Array.update (subSize, x, Array.sub (subSize, x) + szLeave);
                       incAnc (Array.sub (parent, x)))
                in incAnc attachOutside end

              (* Re-thread the detached subtree cleanly: temporarily form the circular thread of
                 the detached subtree alone, extract each spine node's non-spine children segments,
                 and concatenate them in spine order 0 .. sLen - 1! *)
              val () =
                (Array.update (thread, lastSub, leaveNode);
                 Array.update (revThread, leaveNode, lastSub))

              (* Build segment endpoints (firstSeg[i], lastSeg[i]) for each spine node i *)
              val segFirst = Array.array (sLen, 0)
              val segLast = Array.array (sLen, 0)
              val () =
                if sLen = 1 then
                  (Array.update (segFirst, 0, leaveNode);
                   Array.update (segLast, 0, lastSub))
                else
                  let
                    (* For i = 0 .. sLen - 1: w = spineNodes[i].
                       Inside old circular thread of subtree: w's segment spans from w to just before
                       its next spine node or end of parent's subtree!
                       Even simpler: temporarily unlink each spine node's child subtree! *)
                    fun extractSegs i =
                      if i = 0 then
                        let
                          val w = DynArray.sub (spineNodes, 0)
                          val sz0 = Array.sub (spineSubSizes, 0)
                          val lst0 = kthThread (w, sz0)
                          val bef0 = Array.sub (revThread, w)
                          val aft0 = Array.sub (thread, lst0)
                        in
                          Array.update (thread, bef0, aft0);
                          Array.update (revThread, aft0, bef0);
                          Array.update (segFirst, 0, w);
                          Array.update (segLast, 0, lst0);
                          extractSegs 1
                        end
                      else if i < sLen - 1 then
                        let
                          val w = DynArray.sub (spineNodes, i)
                          val szI = Array.sub (spineSubSizes, i)
                          val lstI = kthThread (w, szI)
                          val befI = Array.sub (revThread, w)
                          val aftI = Array.sub (thread, lstI)
                        in
                          Array.update (thread, befI, aftI);
                          Array.update (revThread, aftI, befI);
                          Array.update (segFirst, i, w);
                          Array.update (segLast, i, lstI);
                          extractSegs (i + 1)
                        end
                      else
                        let
                          val w = DynArray.sub (spineNodes, sLen - 1)
                          val szLast = Array.sub (spineSubSizes, sLen - 1)
                          val lstLast = kthThread (w, szLast)
                        in
                          Array.update (segFirst, sLen - 1, w);
                          Array.update (segLast, sLen - 1, lstLast)
                        end
                  in
                    extractSegs 0
                  end

              (* Link segments 0 -> 1 -> ... -> sLen - 1 and splice right after attachOutside *)
              val () =
                let
                  fun chain i =
                    if i >= sLen - 1 then ()
                    else
                      let
                        val l1 = Array.sub (segLast, i)
                        val f2 = Array.sub (segFirst, i + 1)
                      in
                        Array.update (thread, l1, f2);
                        Array.update (revThread, f2, l1);
                        chain (i + 1)
                      end
                in chain 0 end

              val fAll = Array.sub (segFirst, 0)
              val lAll = Array.sub (segLast, sLen - 1)
              val afterOut = Array.sub (thread, attachOutside)
              val () =
                (Array.update (thread, attachOutside, fAll);
                 Array.update (revThread, fAll, attachOutside);
                 Array.update (thread, lAll, afterOut);
                 Array.update (revThread, afterOut, lAll))

              (* Update pi and depth in the re-attached subtree (szLeave nodes starting at attachInSubtree) *)
              (* Wait: since eIn's reduced cost was rcIn (with dirIn = +1 or -1):
                 For attachInSubtree: parent is attachOutside, predArc is eIn.
                 Let's compute new pi[attachInSubtree] directly from pi[attachOutside] and arcCost[eIn],
                 then update every node x in the subtree by deltaPi = newPi - oldPi, and update depth! *)
              val oldPiAttach = Array.sub (pi, attachInSubtree)
              val newPiAttach =
                if newInUp then Array.sub (pi, attachOutside) - Array.sub (arcCost, eIn)
                else Array.sub (pi, attachOutside) + Array.sub (arcCost, eIn)
              val deltaPi = newPiAttach - oldPiAttach
              val _ = (apex, leaveArc, rcIn, dirIn)
              val () =
                let
                  fun updateSub (x, rem) =
                    if rem <= 0 then ()
                    else
                      let val p = Array.sub (parent, x)
                      in
                        Array.update (pi, x, Array.sub (pi, x) + deltaPi);
                        Array.update (depth, x, Array.sub (depth, p) + 1);
                        updateSub (Array.sub (thread, x), rem - 1)
                      end
                in updateSub (attachInSubtree, szLeave) end
            in
              ()
            end

          (* Run Simplex Loop for current arcCost *)
          fun runSimplex (allowArtificial : bool, epsCost : real) : bool =
            let
              val scanLimit = if allowArtificial then numArcs else k
              val blockSize = Int.max (32, Int.min (scanLimit, Real.ceil (Math.sqrt (Real.fromInt scanLimit))))
              val candCap = 16
              val cands = Array.array (candCap, 0)
              val candLen = ref 0
              val scanPtr = ref 0

              fun isEligible a =
                let val st = Array.sub (arcState, a)
                in
                  if st = 1 then false
                  else if st = 0 then
                    Array.sub (arcCap, a) > epsFlow andalso reducedCost a < ~epsCost
                  else
                    Array.sub (arcCap, a) > epsFlow andalso reducedCost a > epsCost
                end

              fun pickEntering () : (int * real * int) option =
                (* First check cached candidate list *)
                let
                  fun bestInCands (i, bestA, bestViol) =
                    if i >= !candLen then (bestA, bestViol)
                    else
                      let
                        val a = Array.sub (cands, i)
                        val st = Array.sub (arcState, a)
                      in
                        if st = 1 orelse Array.sub (arcCap, a) <= epsFlow then
                          bestInCands (i + 1, bestA, bestViol)
                        else
                          let
                            val rc = reducedCost a
                            val viol =
                              if st = 0 andalso rc < ~epsCost then ~rc
                              else if st = 2 andalso rc > epsCost then rc
                              else 0.0
                          in
                            if viol > bestViol then bestInCands (i + 1, a, viol)
                            else bestInCands (i + 1, bestA, bestViol)
                          end
                      end
                  val (ca, cv) = bestInCands (0, ~1, 0.0)
                in
                  if ca >= 0 then
                    SOME (ca, reducedCost ca, if Array.sub (arcState, ca) = 0 then 1 else ~1)
                  else
                    (* Block scan around scanPtr *)
                    let
                      fun scanBlocks checked =
                        if checked >= scanLimit then NONE
                        else
                          let
                            val steps = Int.min (blockSize, scanLimit - checked)
                            val bestA = ref ~1
                            val bestViol = ref 0.0
                            val () = candLen := 0
                            fun step i =
                              if i >= steps then ()
                              else
                                let
                                  val a = !scanPtr
                                  val () = scanPtr := (a + 1) mod scanLimit
                                  val st = Array.sub (arcState, a)
                                in
                                  if st <> 1 andalso Array.sub (arcCap, a) > epsFlow then
                                    let
                                      val rc = reducedCost a
                                      val viol =
                                        if st = 0 andalso rc < ~epsCost then ~rc
                                        else if st = 2 andalso rc > epsCost then rc
                                        else 0.0
                                    in
                                      if viol > 0.0 then
                                        (if !candLen < candCap then
                                           (Array.update (cands, !candLen, a);
                                            candLen := !candLen + 1)
                                         else ();
                                         if viol > !bestViol then
                                           (bestViol := viol; bestA := a)
                                         else ())
                                      else ()
                                    end
                                  else ();
                                  step (i + 1)
                                end
                            val () = step 0
                          in
                            if !bestA >= 0 then
                              let val a = !bestA
                              in SOME (a, reducedCost a, if Array.sub (arcState, a) = 0 then 1 else ~1) end
                            else scanBlocks (checked + steps)
                          end
                    in
                      candLen := 0;
                      scanBlocks 0
                    end
                end

              val unbounded = ref false
              fun loop () =
                case pickEntering () of
                  NONE => ()
                | SOME (eIn, rcIn, dirIn) =>
                    let
                      val uIn = Array.sub (arcSrc, eIn)
                      val vIn = Array.sub (arcDst, eIn)
                      val first = if dirIn = 1 then uIn else vIn
                      val second = if dirIn = 1 then vIn else uIn
                      val apex = lca (first, second)

                      (* Compute theta and leaving arc via Cunningham's strongly-feasible rule:
                         Cycle order: apex -> ... -> first --(eIn)--> second -> ... -> apex.
                         1. Walk first -> apex (< keeps closest to first)
                         2. Check eIn (<= replaces if equal)
                         3. Walk second -> apex (<= keeps closest to apex) *)
                      val theta = ref Real.posInf
                      val leaveSide = ref 0 (* 0 = eIn, 1 = first side, 2 = second side *)
                      val leaveNode = ref ~1

                      fun scanFirst x =
                        if x = apex then ()
                        else
                          let
                            val a = Array.sub (predArc, x)
                            val up = Array.sub (predUp, x)
                            (* On first side, flow goes DOWN along apex -> first, so:
                               up = true (x -> parent) means flow DECREASES;
                               up = false (parent -> x) means flow INCREASES *)
                            val rem =
                              if up then Array.sub (arcFlow, a)
                              else Array.sub (arcCap, a) - Array.sub (arcFlow, a)
                          in
                            if rem < !theta then
                              (theta := rem; leaveSide := 1; leaveNode := x)
                            else ();
                            scanFirst (Array.sub (parent, x))
                          end
                      val () = scanFirst first

                      val () =
                        if Array.sub (arcCap, eIn) <= !theta then
                          (theta := Array.sub (arcCap, eIn); leaveSide := 0; leaveNode := ~1)
                        else ()

                      fun scanSecond x =
                        if x = apex then ()
                        else
                          let
                            val a = Array.sub (predArc, x)
                            val up = Array.sub (predUp, x)
                            (* On second side, flow goes UP along second -> apex, so:
                               up = true (x -> parent) means flow INCREASES;
                               up = false (parent -> x) means flow DECREASES *)
                            val rem =
                              if up then Array.sub (arcCap, a) - Array.sub (arcFlow, a)
                              else Array.sub (arcFlow, a)
                          in
                            if rem <= !theta then
                              (theta := rem; leaveSide := 2; leaveNode := x)
                            else ();
                            scanSecond (Array.sub (parent, x))
                          end
                      val () = scanSecond second

                      val th = !theta
                    in
                      if not (Real.isFinite th) then
                        unbounded := true
                      else
                        let
                          (* Augment flow by th *)
                          val () =
                            if th > 0.0 then
                              let
                                fun clampFlow (a, f) =
                                  if f < 0.0 then 0.0
                                  else
                                    let val capA = Array.sub (arcCap, a)
                                    in if Real.isFinite capA andalso f > capA then capA else f end
                                val () = Array.update (arcFlow, eIn,
                                  clampFlow (eIn, Array.sub (arcFlow, eIn) + (if dirIn = 1 then th else ~th)))
                                fun augFirst x =
                                  if x = apex then ()
                                  else
                                    let val a = Array.sub (predArc, x)
                                    in
                                      Array.update (arcFlow, a,
                                        clampFlow (a, Array.sub (arcFlow, a) + (if Array.sub (predUp, x) then ~th else th)));
                                      augFirst (Array.sub (parent, x))
                                    end
                                fun augSecond x =
                                  if x = apex then ()
                                  else
                                    let val a = Array.sub (predArc, x)
                                    in
                                      Array.update (arcFlow, a,
                                        clampFlow (a, Array.sub (arcFlow, a) + (if Array.sub (predUp, x) then th else ~th)));
                                      augSecond (Array.sub (parent, x))
                                    end
                              in
                                augFirst first;
                                augSecond second
                              end
                            else ()
                        in
                          if !leaveSide = 0 then
                            (* eIn flips between LOWER (0) and UPPER (2) *)
                            Array.update (arcState, eIn, if dirIn = 1 then 2 else 0)
                          else
                            let
                              val lNode = !leaveNode
                              val lArc = Array.sub (predArc, lNode)
                              val lUp = Array.sub (predUp, lNode)
                              (* Leaving arc state:
                                 If on first side: up=true decreased -> LOWER (0); up=false increased -> UPPER (2).
                                 If on second side: up=true increased -> UPPER (2); up=false decreased -> LOWER (0). *)
                              val leaveSt =
                                if !leaveSide = 1 then (if lUp then 0 else 2)
                                else (if lUp then 2 else 0)
                              val (attIn, attOut) =
                                if !leaveSide = 1 then (first, second) else (second, first)
                            in
                              Array.update (arcState, lArc, leaveSt);
                              updateTree (eIn, attIn, attOut, lNode, lArc, apex, rcIn, dirIn)
                            end;
                          loop ()
                        end
                    end
            in
              loop ();
              not (!unbounded)
            end

          (* Phase I: minimize artificial flow *)
          val epsPhase1 = 1.0e~11
          val _ = runSimplex (true, epsPhase1)

          (* Check feasibility: all artificial arcs must have flow <= epsFlow *)
          val infeasible =
            let
              fun chk i =
                if i >= activeCnt then false
                else if Array.sub (arcFlow, k + i) > epsFlow then true
                else chk (i + 1)
            in chk 0 end
        in
          if infeasible then
            {
              status = McfInfeasible,
              totalCost = 0.0,
              edgeFlows = Vector.tabulate (m, fn _ => 0.0),
              potentials = Vector.tabulate (n, fn _ => 0.0)
            }
          else
            let
              (* Transition to Phase II: restore real costs, lock remaining artificial arcs at 0.0 *)
              val () =
                let
                  fun setReal i =
                    if i >= k then ()
                    else
                      (Array.update (arcCost, i, Array.sub (arcRealCost, i));
                       setReal (i + 1))
                  fun lockArt i =
                    if i >= activeCnt then ()
                    else
                      let val a = k + i
                      in
                        Array.update (arcFlow, a, 0.0);
                        Array.update (arcCost, a, 0.0);
                        if Array.sub (arcState, a) = 1 then
                          (* Keep tree artificial arcs strongly feasible: oriented i -> root with posInf cap. *)
                          (Array.update (arcSrc, a, i);
                           Array.update (arcDst, a, root);
                           Array.update (predUp, i, true);
                           Array.update (arcCap, a, Real.posInf))
                        else
                          Array.update (arcCap, a, 0.0);
                        lockArt (i + 1)
                      end
                in
                  setReal 0;
                  lockArt 0
                end
              val () = recomputePiAndDepth ()
              val epsPhase2 = if !maxCostRef <= 0.0 then 1.0e~12 else 1.0e~11 * !maxCostRef
              val ok = runSimplex (false, epsPhase2)
            in
              if not ok then
                {
                  status = McfUnbounded,
                  totalCost = Real.negInf,
                  edgeFlows = Vector.tabulate (m, fn _ => 0.0),
                  potentials = Vector.tabulate (n, fn _ => 0.0)
                }
              else
                let
                  val flows = Array.array (m, 0.0)
                  val totalC = ref 0.0
                  val () =
                    let
                      fun collect i =
                        if i >= k then ()
                        else
                          let
                            val e = Vector.sub (visEdges, i)
                            val f = Array.sub (lowerArr, e) + Array.sub (arcFlow, i)
                          in
                            Array.update (flows, e, f);
                            totalC := !totalC + f * Array.sub (costArr, e);
                            collect (i + 1)
                          end
                    in collect 0 end
                  val pots = Array.array (n, 0.0)
                  val () =
                    let
                      fun collectPi i =
                        if i >= activeCnt then ()
                        else
                          (Array.update (pots, Array.sub (denseToNode, i), Array.sub (pi, i));
                           collectPi (i + 1))
                    in collectPi 0 end
                in
                  {
                    status = McfOptimal,
                    totalCost = !totalC,
                    edgeFlows = Array.vector flows,
                    potentials = Array.vector pots
                  }
                end
            end
        end
    end
end
