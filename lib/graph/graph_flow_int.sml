(* Exact arbitrary-precision (`IntInf.int`) 0-based directed network flows.

   Implements: GRAPH_FLOW_INT *)
structure GraphFlowInt :> GRAPH_FLOW_INT =
struct
  type node_id = GraphCsr.node_id
  type edge_id = GraphCsr.edge_id

  type flow_arc = {
    src : node_id,
    dst : node_id,
    capacity : IntInf.int
  }

  type mcf_arc = {
    src : node_id,
    dst : node_id,
    capacity : IntInf.int,
    unitCost : IntInf.int
  }

  type max_flow_result = {
    source : node_id,
    sink : node_id,
    maxFlow : IntInf.int,
    arcFlows : IntInf.int vector
  }

  type st_cut_result = {
    source : node_id,
    sink : node_id,
    cutCapacity : IntInf.int,
    sourceSide : node_id list,
    sinkSide : node_id list,
    cutArcs : edge_id list
  }

  datatype mcf_status =
      Optimal
    | Infeasible
    | Unbalanced
    | BadCostRange

  type mcf_result = {
    status : mcf_status,
    totalCost : IntInf.int,
    arcFlows : IntInf.int vector,
    potentials : IntInf.int vector
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z4 : IntInf.int = IntInf.fromInt 4

  fun revOf (a : int) : int =
    Word.toInt (Word.xorb (Word.fromInt a, 0w1))

  fun checkNode (n : int, u : node_id) : unit =
    if u < 0 orelse u >= n then
      GraphError.fail (GraphError.InvalidNode,
        "node " ^ Int.toString u ^ " out of range 0.." ^ Int.toString (n - 1))
    else ()

  fun validateFlowSpec (lim : GraphLimits.limits, n : int, arcs : flow_arc vector,
                        src : node_id, dst : node_id) : unit =
    let
      val m = Vector.length arcs
    in
      GraphLimits.checkNodes (lim, n);
      GraphLimits.checkEdges (lim, m);
      checkNode (n, src);
      checkNode (n, dst);
      if src = dst then
        GraphError.fail (GraphError.InvalidArgument, "source and sink must be distinct")
      else ();
      Vector.app (fn {src = u, dst = v, capacity = c} =>
        (checkNode (n, u);
         checkNode (n, v);
         if IntInf.< (c, z0) then
           GraphError.fail (GraphError.InvalidArgument, "negative arc capacity")
         else ())) arcs
    end

  (* ---- Shared residual network for exact IntInf max-flow ---- *)

  type res_net = {
    n : int,
    m : int,
    numPairs : int,
    head : int array,
    toNode : int array,
    nextArc : int array,
    cap : IntInf.int array,
    edgeArc : int array
  }

  fun buildResNet (n : int, arcs : flow_arc vector) : res_net =
    let
      val m = Vector.length arcs
      val edgeArc = Array.array (m, ~1)
      fun countPairs (e, cnt) =
        if e >= m then cnt
        else
          let val {src, dst, capacity} = Vector.sub (arcs, e)
          in
            if src <> dst andalso IntInf.> (capacity, z0) then
              (Array.update (edgeArc, e, 2 * cnt);
               countPairs (e + 1, cnt + 1))
            else
              countPairs (e + 1, cnt)
          end
      val numPairs = countPairs (0, 0)
      val numArcs = 2 * numPairs
      val head = Array.array (n, ~1)
      val toNode = Array.array (numArcs, 0)
      val nextArc = Array.array (numArcs, ~1)
      val cap = Array.array (numArcs, z0)

      fun addArc (slot, u, v, c) =
        (Array.update (toNode, slot, v);
         Array.update (cap, slot, c);
         Array.update (nextArc, slot, Array.sub (head, u));
         Array.update (head, u, slot))

      fun fill e =
        if e >= m then ()
        else
          let val slot = Array.sub (edgeArc, e)
          in
            if slot >= 0 then
              let val {src, dst, capacity} = Vector.sub (arcs, e)
              in
                addArc (slot, src, dst, capacity);
                addArc (slot + 1, dst, src, z0)
              end
            else ();
            fill (e + 1)
          end
      val () = fill 0
    in
      {
        n = n,
        m = m,
        numPairs = numPairs,
        head = head,
        toNode = toNode,
        nextArc = nextArc,
        cap = cap,
        edgeArc = edgeArc
      }
    end

  fun extractArcFlows (net : res_net) : IntInf.int vector =
    let
      val m = #m net
      val edgeArc = #edgeArc net
      val cap = #cap net
    in
      Vector.tabulate (m, fn e =>
        let val a = Array.sub (edgeArc, e)
        in if a < 0 then z0 else Array.sub (cap, a + 1) end)
    end

  (* ---- Goldberg-Tarjan Highest-Label Push-Relabel (global + gap relabeling) ---- *)

  fun runPushRelabelCore (n : int, arcs : flow_arc vector,
                          src : node_id, dst : node_id) : {
    maxFlow : IntInf.int,
    arcFlows : IntInf.int vector,
    net : res_net
  } =
    let
      val net = buildResNet (n, arcs)
      val head = #head net
      val toNode = #toNode net
      val nextArc = #nextArc net
      val cap = #cap net
    in
      if #numPairs net = 0 then
        {maxFlow = z0, arcFlows = Vector.tabulate (#m net, fn _ => z0), net = net}
      else
        let
          val height = Array.array (n, n)
          val excess = Array.array (n, z0)
          val curArc = Array.tabulate (n, fn i => Array.sub (head, i))
          val countH = Array.array (n + 1, 0)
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
                 andalso not (Array.sub (inBucket, u))
                 andalso IntInf.> (Array.sub (excess, u), z0) then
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
                       if Array.sub (height, u) = h
                          andalso IntInf.> (Array.sub (excess, u), z0) then
                         (maxH := h; SOME u)
                       else
                         findH h)
                  end
            in
              findH (!maxH)
            end

          fun globalRelabel () : unit =
            let
              fun clr i =
                if i >= n then ()
                else
                  (Array.update (height, i, n);
                   Array.update (curArc, i, Array.sub (head, i));
                   Array.update (buckets, i, ~1);
                   Array.update (inBucket, i, false);
                   Array.update (countH, i, 0);
                   clr (i + 1))
              val () = clr 0
              val () = Array.update (countH, n, 0)
              val () = Array.update (height, dst, 0)
              val () = Array.update (countH, 0, 1)
              val () = Array.update (q, 0, dst)
              val tail = ref 1
              fun bfs h =
                if h >= !tail then ()
                else
                  let
                    val v = Array.sub (q, h)
                    val nh = Array.sub (height, v) + 1
                    fun scan a =
                      if a < 0 then ()
                      else
                        let
                          val u = Array.sub (toNode, a)
                          val r = revOf a
                        in
                          if u <> src andalso Array.sub (height, u) = n
                             andalso IntInf.> (Array.sub (cap, r), z0) then
                            (Array.update (height, u, nh);
                             Array.update (countH, nh, Array.sub (countH, nh) + 1);
                             Array.update (q, !tail, u);
                             tail := !tail + 1)
                          else ();
                          scan (Array.sub (nextArc, a))
                        end
                  in
                    scan (Array.sub (head, v));
                    bfs (h + 1)
                  end
              val () = bfs 0
              val () = maxH := ~1
              fun react i =
                if i >= n then ()
                else
                  (if i <> src andalso i <> dst
                      andalso Array.sub (height, i) < n
                      andalso IntInf.> (Array.sub (excess, i), z0) then
                     addActive i
                   else ();
                   react (i + 1))
            in
              react 0;
              relabels := 0
            end

          fun pushArc (u : node_id, a : int) : unit =
            let
              val v = Array.sub (toNode, a)
              val d = IntInf.min (Array.sub (excess, u), Array.sub (cap, a))
              val r = revOf a
            in
              Array.update (cap, a, IntInf.- (Array.sub (cap, a), d));
              Array.update (cap, r, IntInf.+ (Array.sub (cap, r), d));
              Array.update (excess, u, IntInf.- (Array.sub (excess, u), d));
              Array.update (excess, v, IntInf.+ (Array.sub (excess, v), d));
              addActive v
            end

          fun relabel (u : node_id) : unit =
            let
              val oldH = Array.sub (height, u)
              val minNH = ref n
              fun scan a =
                if a < 0 then ()
                else
                  let val v = Array.sub (toNode, a)
                  in
                    if v <> src andalso IntInf.> (Array.sub (cap, a), z0) then
                      let val nh = Array.sub (height, v) + 1
                      in if nh < !minNH then minNH := nh else () end
                    else ();
                    scan (Array.sub (nextArc, a))
                  end
              val () = scan (Array.sub (head, u))
              val newH = !minNH
            in
              if oldH < n then
                Array.update (countH, oldH, Int.max (0, Array.sub (countH, oldH) - 1))
              else ();
              Array.update (height, u, newH);
              if newH < n then
                Array.update (countH, newH, Array.sub (countH, newH) + 1)
              else ();
              Array.update (curArc, u, Array.sub (head, u));
              relabels := !relabels + 1;
              if oldH < n andalso Array.sub (countH, oldH) = 0 then
                let
                  fun gapLift v =
                    if v >= n then ()
                    else
                      (if v <> dst andalso v <> src then
                         let val hv = Array.sub (height, v)
                         in
                           if hv > oldH andalso hv < n then
                             (Array.update (countH, hv, Int.max (0, Array.sub (countH, hv) - 1));
                              Array.update (height, v, n))
                           else ()
                         end
                       else ();
                       gapLift (v + 1))
                in
                  gapLift 0
                end
              else ()
            end

          fun discharge (u : node_id) : unit =
            let
              fun loop () =
                if not (IntInf.> (Array.sub (excess, u), z0))
                   orelse Array.sub (height, u) >= n then ()
                else
                  let val a = Array.sub (curArc, u)
                  in
                    if a < 0 then
                      (relabel u;
                       if Array.sub (height, u) < n then loop () else ())
                    else
                      let
                        val v = Array.sub (toNode, a)
                        val c = Array.sub (cap, a)
                      in
                        if v <> src andalso IntInf.> (c, z0)
                           andalso Array.sub (height, u) = Array.sub (height, v) + 1 then
                          (pushArc (u, a);
                           if Array.sub (cap, a) = z0 then
                             Array.update (curArc, u, Array.sub (nextArc, a))
                           else ();
                           if IntInf.> (Array.sub (excess, u), z0) then loop () else ())
                        else
                          (Array.update (curArc, u, Array.sub (nextArc, a));
                           loop ())
                      end
                  end
            in
              loop ()
            end

          (* Phase 1: push maximum preflow from src to dst *)
          val () = globalRelabel ()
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
                    if IntInf.> (c, z0) then
                      (Array.update (cap, a, z0);
                       Array.update (cap, r, IntInf.+ (Array.sub (cap, r), c));
                       Array.update (excess, src, IntInf.- (Array.sub (excess, src), c));
                       Array.update (excess, v, IntInf.+ (Array.sub (excess, v), c));
                       addActive v)
                    else ();
                    saturateSrc (Array.sub (nextArc, a))
                  end
            in
              saturateSrc (Array.sub (head, src))
            end

          val relabelThreshold = Int.max (64, 2 * n)
          fun phase1 () =
            case popHighest () of
              NONE => ()
            | SOME u =>
                (discharge u;
                 if !relabels >= relabelThreshold then globalRelabel () else ();
                 phase1 ())
          val () = phase1 ()
          val flowVal = Array.sub (excess, dst)

          (* Phase 2: convert maximum preflow into exact flow via iterative DFS
             positive-flow cycle cancellation and reverse-topological excess return. *)
          fun hasLeftover i =
            if i >= n then false
            else if i <> src andalso i <> dst andalso IntInf.> (Array.sub (excess, i), z0) then true
            else hasLeftover (i + 1)

          val () =
            if hasLeftover 0 then
              let
                val color = Array.array (n, 0)
                val dfsCur = Array.tabulate (n, fn i => Array.sub (head, i))
                val dfsNode = Array.array (n + 1, 0)
                val dfsInArc = Array.array (n + 1, ~1)
                val posOnStk = Array.array (n, ~1)
                val finishOrder = DynArray.new (n, 0)

                fun nextPosFlowArc a =
                  if a < 0 then ~1
                  else if a mod 2 = 0 andalso IntInf.> (Array.sub (cap, a + 1), z0) then a
                  else nextPosFlowArc (Array.sub (nextArc, a))

                fun dfsFrom start =
                  let
                    val sp = ref 1
                    val () =
                      (Array.update (dfsNode, 0, start);
                       Array.update (dfsInArc, 0, ~1);
                       Array.update (color, start, 1);
                       Array.update (posOnStk, start, 0))
                    fun loop () =
                      if !sp <= 0 then ()
                      else
                        let
                          val top = !sp - 1
                          val u = Array.sub (dfsNode, top)
                          val a = nextPosFlowArc (Array.sub (dfsCur, u))
                          val () = Array.update (dfsCur, u, a)
                        in
                          if a < 0 then
                            (Array.update (color, u, 2);
                             Array.update (posOnStk, u, ~1);
                             sp := top;
                             DynArray.push (finishOrder, u);
                             loop ())
                          else
                            let
                              val v = Array.sub (toNode, a)
                              val cv = Array.sub (color, v)
                            in
                              if cv = 0 then
                                (Array.update (dfsNode, !sp, v);
                                 Array.update (dfsInArc, !sp, a);
                                 Array.update (color, v, 1);
                                 Array.update (posOnStk, v, !sp);
                                 sp := !sp + 1;
                                 loop ())
                              else if cv = 2 then
                                (Array.update (dfsCur, u, Array.sub (nextArc, a));
                                 loop ())
                              else
                                (* Positive-flow directed cycle found: cancel bottleneck delta *)
                                let
                                  val pV = Array.sub (posOnStk, v)
                                  fun minFlow (j, mn) =
                                    if j > top then mn
                                    else
                                      let val e = Array.sub (dfsInArc, j)
                                      in minFlow (j + 1, IntInf.min (mn, Array.sub (cap, e + 1))) end
                                  val delta = minFlow (pV + 1, Array.sub (cap, a + 1))
                                  val () =
                                    (Array.update (cap, a, IntInf.+ (Array.sub (cap, a), delta));
                                     Array.update (cap, a + 1, IntInf.- (Array.sub (cap, a + 1), delta)))
                                  fun subCycle (j, firstZero) =
                                    if j > top then firstZero
                                    else
                                      let
                                        val e = Array.sub (dfsInArc, j)
                                        val nf = IntInf.- (Array.sub (cap, e + 1), delta)
                                      in
                                        Array.update (cap, e, IntInf.+ (Array.sub (cap, e), delta));
                                        Array.update (cap, e + 1, nf);
                                        let val fz = if firstZero < 0 andalso nf = z0 then j else firstZero
                                        in subCycle (j + 1, fz) end
                                      end
                                  val cutK = subCycle (pV + 1, ~1)
                                in
                                  if cutK >= 0 then
                                    let
                                      fun unwind j =
                                        if j > top then ()
                                        else
                                          let val w = Array.sub (dfsNode, j)
                                          in
                                            Array.update (color, w, 0);
                                            Array.update (posOnStk, w, ~1);
                                            Array.update (dfsCur, w, Array.sub (head, w));
                                            unwind (j + 1)
                                          end
                                      val () = unwind cutK
                                      val parentU = Array.sub (dfsNode, cutK - 1)
                                      val satArc = Array.sub (dfsInArc, cutK)
                                    in
                                      sp := cutK;
                                      Array.update (dfsCur, parentU, Array.sub (nextArc, satArc));
                                      loop ()
                                    end
                                  else
                                    (Array.update (dfsCur, u, Array.sub (nextArc, a));
                                     loop ())
                                end
                            end
                        end
                  in
                    loop ()
                  end

                fun runAllDfs u =
                  if u >= n then ()
                  else (if Array.sub (color, u) = 0 then dfsFrom u else (); runAllDfs (u + 1))
                val () = runAllDfs 0

                (* Push excess backwards in reverse topological order (finishOrder forward) *)
                val fLen = DynArray.length finishOrder
                fun returnExcess idx =
                  if idx >= fLen then ()
                  else
                    let val v = DynArray.sub (finishOrder, idx)
                    in
                      if v <> src andalso v <> dst andalso IntInf.> (Array.sub (excess, v), z0) then
                        let
                          fun pushBack a =
                            if a < 0 orelse not (IntInf.> (Array.sub (excess, v), z0)) then ()
                            else
                              (if a mod 2 = 1 andalso IntInf.> (Array.sub (cap, a), z0) then
                                 let
                                   val u = Array.sub (toNode, a)
                                   val d = IntInf.min (Array.sub (excess, v), Array.sub (cap, a))
                                 in
                                   Array.update (cap, a, IntInf.- (Array.sub (cap, a), d));
                                   Array.update (cap, a - 1, IntInf.+ (Array.sub (cap, a - 1), d));
                                   Array.update (excess, v, IntInf.- (Array.sub (excess, v), d));
                                   Array.update (excess, u, IntInf.+ (Array.sub (excess, u), d))
                                 end
                               else ();
                               pushBack (Array.sub (nextArc, a)))
                        in
                          pushBack (Array.sub (head, v))
                        end
                      else ();
                      returnExcess (idx + 1)
                    end
              in
                returnExcess 0
              end
            else ()
        in
          {
            maxFlow = flowVal,
            arcFlows = extractArcFlows net,
            net = net
          }
        end
    end

  fun maxFlowPushRelabel (lim : GraphLimits.limits)
                         {nodeCount, arcs, source, sink} : max_flow_result =
    let
      val () = validateFlowSpec (lim, nodeCount, arcs, source, sink)
      val {maxFlow, arcFlows, ...} = runPushRelabelCore (nodeCount, arcs, source, sink)
    in
      {source = source, sink = sink, maxFlow = maxFlow, arcFlows = arcFlows}
    end

  (* ---- Exact IntInf Dinic Max-Flow (iterative blocking-flow DFS) ---- *)

  fun maxFlowDinic (lim : GraphLimits.limits)
                   {nodeCount, arcs, source, sink} : max_flow_result =
    let
      val () = validateFlowSpec (lim, nodeCount, arcs, source, sink)
      val net = buildResNet (nodeCount, arcs)
      val n = #n net
      val head = #head net
      val toNode = #toNode net
      val nextArc = #nextArc net
      val cap = #cap net
    in
      if #numPairs net = 0 then
        {source = source, sink = sink, maxFlow = z0,
         arcFlows = Vector.tabulate (#m net, fn _ => z0)}
      else
        let
          val infCap =
            let
              fun sumSrc (a, acc) =
                if a < 0 then IntInf.+ (acc, z1)
                else sumSrc (Array.sub (nextArc, a), IntInf.+ (acc, Array.sub (cap, a)))
            in
              sumSrc (Array.sub (head, source), z0)
            end
          val level = Array.array (n, ~1)
          val curArc = Array.array (n, ~1)
          val q = Array.array (n, 0)
          val stkNode = Array.array (n, 0)
          val stkArc = Array.array (n, ~1)
          val stkLim = Array.array (n, z0)
          val totalFlow = ref z0

          fun bfs () : bool =
            let
              val () = Array.modify (fn _ => ~1) level
              val () = Array.update (level, source, 0)
              val () = Array.update (q, 0, source)
              val tail = ref 1
              fun loop h =
                if h >= !tail then ()
                else
                  let
                    val u = Array.sub (q, h)
                    val nl = Array.sub (level, u) + 1
                    fun scan a =
                      if a < 0 then ()
                      else
                        let val v = Array.sub (toNode, a)
                        in
                          if Array.sub (level, v) < 0 andalso IntInf.> (Array.sub (cap, a), z0) then
                            (Array.update (level, v, nl);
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
              Array.sub (level, sink) >= 0
            end

          fun blockingDfs () : unit =
            let
              fun initCur i =
                if i >= n then ()
                else (Array.update (curArc, i, Array.sub (head, i)); initCur (i + 1))
              val () = initCur 0
              val sp = ref 1
              val () =
                (Array.update (stkNode, 0, source);
                 Array.update (stkArc, 0, Array.sub (curArc, source));
                 Array.update (stkLim, 0, infCap))

              fun dfsLoop () =
                if !sp <= 0 then ()
                else
                  let
                    val topIdx = !sp - 1
                    val u = Array.sub (stkNode, topIdx)
                    val a = Array.sub (stkArc, topIdx)
                    val limF = Array.sub (stkLim, topIdx)
                  in
                    if u = sink then
                      let
                        val pushed = limF
                        val () = totalFlow := IntInf.+ (!totalFlow, pushed)
                        val firstSat = ref ~1
                        fun aug k =
                          if k >= topIdx then ()
                          else
                            let
                              val ak = Array.sub (stkArc, k)
                              val newC = IntInf.- (Array.sub (cap, ak), pushed)
                              val r = revOf ak
                            in
                              Array.update (cap, ak, newC);
                              Array.update (cap, r, IntInf.+ (Array.sub (cap, r), pushed));
                              if !firstSat < 0 andalso newC = z0 then firstSat := k else ();
                              aug (k + 1)
                            end
                        val () = aug 0
                        val satK = if !firstSat < 0 then 0 else !firstSat
                        fun adjustLim k =
                          if k > satK then ()
                          else
                            (if k > 0 then
                               Array.update (stkLim, k, IntInf.- (Array.sub (stkLim, k), pushed))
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
                      (Array.update (level, u, ~1);
                       sp := topIdx;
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
                        if Array.sub (level, v) = Array.sub (level, u) + 1
                           andalso IntInf.> (c, z0) then
                          let val nextLim = IntInf.min (limF, c)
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

          fun phases () =
            if bfs () then (blockingDfs (); phases ()) else ()
          val () = phases ()
        in
          {
            source = source,
            sink = sink,
            maxFlow = !totalFlow,
            arcFlows = extractArcFlows net
          }
        end
    end

  (* ---- Exact Minimum s-t Cut ---- *)

  fun minStCut (lim : GraphLimits.limits)
               {nodeCount, arcs, source, sink} : st_cut_result =
    let
      val () = validateFlowSpec (lim, nodeCount, arcs, source, sink)
      val {net, ...} = runPushRelabelCore (nodeCount, arcs, source, sink)
      val head = #head net
      val toNode = #toNode net
      val nextArc = #nextArc net
      val cap = #cap net

      val inS = Array.array (nodeCount, false)
      val q = Array.array (nodeCount, 0)
      val () = (Array.update (inS, source, true); Array.update (q, 0, source))
      val tail = ref 1
      fun bfs h =
        if h >= !tail then ()
        else
          let
            val u = Array.sub (q, h)
            fun scan a =
              if a < 0 then ()
              else
                let val v = Array.sub (toNode, a)
                in
                  if not (Array.sub (inS, v)) andalso IntInf.> (Array.sub (cap, a), z0) then
                    (Array.update (inS, v, true);
                     Array.update (q, !tail, v);
                     tail := !tail + 1)
                  else ();
                  scan (Array.sub (nextArc, a))
                end
          in
            scan (Array.sub (head, u));
            bfs (h + 1)
          end
      val () = bfs 0

      fun splitSides (u, sRev, tRev) =
        if u >= nodeCount then (List.rev sRev, List.rev tRev)
        else if Array.sub (inS, u) then splitSides (u + 1, u :: sRev, tRev)
        else splitSides (u + 1, sRev, u :: tRev)
      val (sourceSide, sinkSide) = splitSides (0, [], [])

      val m = Vector.length arcs
      fun collectCut (e, revIds, capAcc) =
        if e >= m then (List.rev revIds, capAcc)
        else
          let val {src = u, dst = v, capacity = c} = Vector.sub (arcs, e)
          in
            if Array.sub (inS, u) andalso not (Array.sub (inS, v)) then
              collectCut (e + 1, e :: revIds, IntInf.+ (capAcc, c))
            else
              collectCut (e + 1, revIds, capAcc)
          end
      val (cutArcs, cutCapacity) = collectCut (0, [], z0)
    in
      {
        source = source,
        sink = sink,
        cutCapacity = cutCapacity,
        sourceSide = sourceSide,
        sinkSide = sinkSide,
        cutArcs = cutArcs
      }
    end

  (* ---- Goldberg-Tarjan Cost-Scaling Push-Relabel Min-Cost Flow ---- *)

  fun solveBalancedCostScaling (nNodes : int,
                                arcs : (int * int * IntInf.int * IntInf.int * IntInf.int) vector)
      : {ok : bool, flows : IntInf.int vector, potentials : IntInf.int vector} =
    (* arcs entries: (u, v, cap, unitCost, initFlow) where initFlow is already feasible *)
    let
      val k = Vector.length arcs
      val numArcs = 2 * k
      val head = Array.array (nNodes, ~1)
      val fromNode = Array.array (numArcs, 0)
      val toNode = Array.array (numArcs, 0)
      val nextArc = Array.array (numArcs, ~1)
      val cap = Array.array (numArcs, z0)
      val unitC = Array.array (numArcs, z0)
      val scaledC = Array.array (numArcs, z0)
      val scaleFactor = IntInf.fromInt (nNodes + 1)
      val maxAbsC = ref z0

      fun addRes (slot, u, v, rc, c) =
        (Array.update (fromNode, slot, u);
         Array.update (toNode, slot, v);
         Array.update (cap, slot, rc);
         Array.update (unitC, slot, c);
         Array.update (scaledC, slot, IntInf.* (c, scaleFactor));
         Array.update (nextArc, slot, Array.sub (head, u));
         Array.update (head, u, slot))

      fun build i =
        if i >= k then ()
        else
          let
            val (u, v, cCap, cUnit, f0) = Vector.sub (arcs, i)
            val absC = IntInf.abs cUnit
          in
            if IntInf.> (absC, !maxAbsC) then maxAbsC := absC else ();
            addRes (2 * i, u, v, IntInf.- (cCap, f0), cUnit);
            addRes (2 * i + 1, v, u, f0, IntInf.~ cUnit);
            build (i + 1)
          end
      val () = build 0

      val pi = Array.array (nNodes, z0)
      val excess = Array.array (nNodes, z0)
      val curArc = Array.array (nNodes, ~1)

      val () =
        if IntInf.> (!maxAbsC, z0) then
          let
            val qCap = nNodes + 2
            val qBuf = Array.array (qCap, 0)
            val qHead = ref 0
            val qTail = ref 0
            val inQ = Array.array (nNodes, false)
            val relabels = ref 0

            fun qPush u =
              if Array.sub (inQ, u) then ()
              else
                let val t = !qTail
                in
                  Array.update (inQ, u, true);
                  Array.update (qBuf, t, u);
                  qTail := (t + 1) mod qCap
                end

            fun qPop () =
              if !qHead = !qTail then NONE
              else
                let
                  val h = !qHead
                  val u = Array.sub (qBuf, h)
                in
                  qHead := (h + 1) mod qCap;
                  Array.update (inQ, u, false);
                  SOME u
                end

            (* Goldberg's O(V + E) Dial-bucket Price Update preserving eps-optimality *)
            val maxB = nNodes
            val rank = Array.array (nNodes, 0)
            val settled = Array.array (nNodes, false)
            val bHead = Array.array (maxB + 1, ~1)
            val bPrev = Array.array (nNodes, ~1)
            val bNext = Array.array (nNodes, ~1)
            val inBucket = Array.array (nNodes, ~1)

            fun bucketRemove u =
              let val b = Array.sub (inBucket, u)
              in
                if b < 0 then ()
                else
                  let
                    val p = Array.sub (bPrev, u)
                    val nx = Array.sub (bNext, u)
                  in
                    if p >= 0 then Array.update (bNext, p, nx)
                    else Array.update (bHead, b, nx);
                    if nx >= 0 then Array.update (bPrev, nx, p) else ();
                    Array.update (bPrev, u, ~1);
                    Array.update (bNext, u, ~1);
                    Array.update (inBucket, u, ~1)
                  end
              end

            fun bucketInsert (u, b) =
              let val h = Array.sub (bHead, b)
              in
                Array.update (bPrev, u, ~1);
                Array.update (bNext, u, h);
                if h >= 0 then Array.update (bPrev, h, u) else ();
                Array.update (bHead, b, u);
                Array.update (inBucket, u, b)
              end

            fun priceUpdate (eps : IntInf.int) : unit =
              let
                val activeCnt = ref 0
                fun initBuckets b =
                  if b > maxB then ()
                  else (Array.update (bHead, b, ~1); initBuckets (b + 1))
                val () = initBuckets 0
                fun initNodes u =
                  if u >= nNodes then ()
                  else
                    let val ex = Array.sub (excess, u)
                    in
                      Array.update (settled, u, false);
                      Array.update (bPrev, u, ~1);
                      Array.update (bNext, u, ~1);
                      Array.update (inBucket, u, ~1);
                      if IntInf.< (ex, z0) then
                        (Array.update (rank, u, 0);
                         bucketInsert (u, 0))
                      else
                        (Array.update (rank, u, maxB + 1);
                         if IntInf.> (ex, z0) then activeCnt := !activeCnt + 1 else ());
                      initNodes (u + 1)
                    end
                val () = initNodes 0
              in
                if !activeCnt = 0 then relabels := 0
                else
                  let
                    val maxBZ = IntInf.fromInt maxB
                    val reachedActive = ref 0
                    val lastB = ref 0

                    fun scanBuckets b =
                      if b > maxB then ()
                      else
                        let
                          fun drain () =
                            let val v = Array.sub (bHead, b)
                            in
                              if v < 0 then ()
                              else
                                (bucketRemove v;
                                 Array.update (settled, v, true);
                                 if IntInf.> (Array.sub (excess, v), z0) then
                                   reachedActive := !reachedActive + 1
                                 else ();
                                 let
                                   val piV = Array.sub (pi, v)
                                   fun scanArc a =
                                     if a < 0 then ()
                                     else
                                       let
                                         val u = Array.sub (toNode, a)
                                         val r = revOf a
                                       in
                                         if not (Array.sub (settled, u))
                                            andalso IntInf.> (Array.sub (cap, r), z0) then
                                           let
                                             val rc = IntInf.- (IntInf.+ (Array.sub (scaledC, r), Array.sub (pi, u)), piV)
                                             val step =
                                               if IntInf.< (rc, z0) then 0
                                               else
                                                 let val q = IntInf.div (rc, eps)
                                                 in
                                                   if IntInf.>= (q, maxBZ) then maxB + 1
                                                   else IntInf.toInt q + 1
                                                 end
                                             val nr = b + step
                                           in
                                             if nr <= maxB andalso nr < Array.sub (rank, u) then
                                               (bucketRemove u;
                                                Array.update (rank, u, nr);
                                                bucketInsert (u, nr))
                                             else ()
                                           end
                                         else ();
                                         scanArc (Array.sub (nextArc, a))
                                       end
                                 in
                                   scanArc (Array.sub (head, v))
                                 end;
                                 drain ())
                            end
                        in
                          drain ();
                          lastB := b;
                          if !reachedActive >= !activeCnt then ()
                          else scanBuckets (b + 1)
                        end

                    val () = scanBuckets 0
                    val unreachedR = IntInf.fromInt (!lastB + 1)
                    fun applyShift u =
                      if u >= nNodes then ()
                      else
                        let
                          val rZ =
                            if Array.sub (settled, u) then IntInf.fromInt (Array.sub (rank, u))
                            else unreachedR
                        in
                          if IntInf.> (rZ, z0) then
                            (Array.update (pi, u, IntInf.- (Array.sub (pi, u), IntInf.* (rZ, eps)));
                             Array.update (curArc, u, Array.sub (head, u)))
                          else ();
                          applyShift (u + 1)
                        end
                  in
                    applyShift 0;
                    relabels := 0
                  end
              end

            val priceUpdateFreq = Int.max (32, 2 * nNodes)

            fun refine (eps : IntInf.int) : unit =
              let
                (* 1. Saturate every negative reduced-cost residual arc *)
                fun satAll a =
                  if a >= numArcs then ()
                  else
                    let val rc = Array.sub (cap, a)
                    in
                      if IntInf.> (rc, z0) then
                        let
                          val u = Array.sub (fromNode, a)
                          val v = Array.sub (toNode, a)
                          val redC = IntInf.- (IntInf.+ (Array.sub (scaledC, a), Array.sub (pi, u)), Array.sub (pi, v))
                        in
                          if IntInf.< (redC, z0) then
                            let val r = revOf a
                            in
                              Array.update (cap, a, z0);
                              Array.update (cap, r, IntInf.+ (Array.sub (cap, r), rc));
                              Array.update (excess, u, IntInf.- (Array.sub (excess, u), rc));
                              Array.update (excess, v, IntInf.+ (Array.sub (excess, v), rc))
                            end
                          else ()
                        end
                      else ();
                      satAll (a + 1)
                    end
                val () = satAll 0

                val () = (qHead := 0; qTail := 0; relabels := 0)
                fun seedActive u =
                  if u >= nNodes then ()
                  else
                    (Array.update (curArc, u, Array.sub (head, u));
                     Array.update (inQ, u, false);
                     if IntInf.> (Array.sub (excess, u), z0) then qPush u else ();
                     seedActive (u + 1))
                val () = seedActive 0

                fun relabelNode u =
                  let
                    fun findMax (a, bestOpt) =
                      if a < 0 then bestOpt
                      else if IntInf.> (Array.sub (cap, a), z0) then
                        let
                          val v = Array.sub (toNode, a)
                          val cand = IntInf.- (IntInf.- (Array.sub (pi, v), Array.sub (scaledC, a)), eps)
                          val nextBest =
                            case bestOpt of
                              NONE => SOME cand
                            | SOME cur => SOME (if IntInf.> (cand, cur) then cand else cur)
                        in
                          findMax (Array.sub (nextArc, a), nextBest)
                        end
                      else findMax (Array.sub (nextArc, a), bestOpt)
                  in
                    case findMax (Array.sub (head, u), NONE) of
                      SOME newPi =>
                        (Array.update (pi, u, newPi);
                         Array.update (curArc, u, Array.sub (head, u));
                         relabels := !relabels + 1)
                    | NONE => ()
                  end

                fun discharge u =
                  if not (IntInf.> (Array.sub (excess, u), z0)) then ()
                  else
                    let val a = Array.sub (curArc, u)
                    in
                      if a < 0 then
                        (relabelNode u;
                         if !relabels >= priceUpdateFreq then priceUpdate eps else ();
                         discharge u)
                      else
                        let
                          val rc = Array.sub (cap, a)
                          val v = Array.sub (toNode, a)
                          val redC = IntInf.- (IntInf.+ (Array.sub (scaledC, a), Array.sub (pi, u)), Array.sub (pi, v))
                        in
                          if IntInf.> (rc, z0) andalso IntInf.< (redC, z0) then
                            let
                              val d = IntInf.min (Array.sub (excess, u), rc)
                              val r = revOf a
                            in
                              Array.update (cap, a, IntInf.- (rc, d));
                              Array.update (cap, r, IntInf.+ (Array.sub (cap, r), d));
                              Array.update (excess, u, IntInf.- (Array.sub (excess, u), d));
                              Array.update (excess, v, IntInf.+ (Array.sub (excess, v), d));
                              if IntInf.> (Array.sub (excess, v), z0) then qPush v else ();
                              if Array.sub (cap, a) = z0 then
                                Array.update (curArc, u, Array.sub (nextArc, a))
                              else ();
                              discharge u
                            end
                          else
                            (Array.update (curArc, u, Array.sub (nextArc, a));
                             discharge u)
                        end
                    end

                fun drainQ () =
                  case qPop () of
                    NONE => ()
                  | SOME u => (discharge u; drainQ ())
              in
                drainQ ()
              end

            val initEps = IntInf.max (IntInf.fromInt 2, IntInf.* (!maxAbsC, scaleFactor))
            fun scaleLoop eps =
              let
                val nextEps =
                  if IntInf.<= (eps, z1) then z0
                  else IntInf.max (z1, IntInf.div (eps, z4))
              in
                if nextEps = z0 then ()
                else (refine nextEps; scaleLoop nextEps)
              end
          in
            scaleLoop initEps
          end
        else ()

      (* Recover exact unscaled integer dual potentials satisfying
         unitCost(u, v) + piOrig[u] - piOrig[v] >= 0 on every residual arc via SPFA. *)
      val piOrig = Array.tabulate (nNodes, fn u => IntInf.div (Array.sub (pi, u), scaleFactor))
      val spfaCap = nNodes + 2
      val spfaQ = Array.array (spfaCap, 0)
      val spfaH = ref 0
      val spfaT = ref 0
      val spfaInQ = Array.array (nNodes, false)
      val spfaLen = Array.array (nNodes, 0)

      fun spfaPush u =
        if Array.sub (spfaInQ, u) then ()
        else
          let val t = !spfaT
          in
            Array.update (spfaInQ, u, true);
            Array.update (spfaQ, t, u);
            spfaT := (t + 1) mod spfaCap
          end

      val () =
        let
          fun seed u =
            if u >= nNodes then ()
            else (spfaPush u; seed (u + 1))
        in seed 0 end

      fun spfaLoop () : bool =
        if !spfaH = !spfaT then true
        else
          let
            val h = !spfaH
            val u = Array.sub (spfaQ, h)
            val () = spfaH := (h + 1) mod spfaCap
            val () = Array.update (spfaInQ, u, false)
            val pu = Array.sub (piOrig, u)
            val lu = Array.sub (spfaLen, u)
            fun relax a =
              if a < 0 then true
              else if IntInf.> (Array.sub (cap, a), z0) then
                let
                  val v = Array.sub (toNode, a)
                  val cand = IntInf.+ (pu, Array.sub (unitC, a))
                in
                  if IntInf.< (cand, Array.sub (piOrig, v)) then
                    let val nl = lu + 1
                    in
                      if nl >= nNodes then false
                      else
                        (Array.update (piOrig, v, cand);
                         Array.update (spfaLen, v, nl);
                         spfaPush v;
                         relax (Array.sub (nextArc, a)))
                    end
                  else relax (Array.sub (nextArc, a))
                end
              else relax (Array.sub (nextArc, a))
          in
            if relax (Array.sub (head, u)) then spfaLoop () else false
          end

      val okPot = spfaLoop ()
      val basePi = if nNodes > 0 then Array.sub (piOrig, 0) else z0
      val potVec = Vector.tabulate (nNodes, fn u => IntInf.- (Array.sub (piOrig, u), basePi))
      val flowsVec = Vector.tabulate (k, fn i => Array.sub (cap, 2 * i + 1))
    in
      {ok = okPot, flows = flowsVec, potentials = potVec}
    end

  fun minCostFlow (lim : GraphLimits.limits)
                  {nodeCount, arcs, supply, allowMaxFlow} : mcf_result =
    let
      val m = Vector.length arcs
      val () = GraphLimits.checkNodes (lim, nodeCount)
      val () = GraphLimits.checkEdges (lim, m)
      val () =
        if Vector.length supply <> nodeCount then
          GraphError.fail (GraphError.InvalidArgument,
            "supply vector length does not match nodeCount")
        else ()
      val () =
        Vector.app (fn {src, dst, capacity, ...} =>
          (checkNode (nodeCount, src);
           checkNode (nodeCount, dst);
           if IntInf.< (capacity, z0) then
             GraphError.fail (GraphError.InvalidArgument, "negative arc capacity")
           else ())) arcs
      val zeroFlows = Vector.tabulate (m, fn _ => z0)
      val zeroPots = Vector.tabulate (nodeCount, fn _ => z0)
    in
      if nodeCount = 0 then
        {status = Optimal, totalCost = z0, arcFlows = zeroFlows, potentials = zeroPots}
      else
        let
          val totalSup = Vector.foldl IntInf.+ z0 supply
        in
          if not allowMaxFlow andalso totalSup <> z0 then
            {status = Unbalanced, totalCost = z0, arcFlows = zeroFlows, potentials = zeroPots}
          else
            let
              (* Partition arcs into non-loop positive-capacity arcs vs self-loops/zero-cap *)
              val nonLoopIdx = Array.array (m, ~1)
              val nonLoopArcs = DynArray.new (Int.max (4, m), (0, 0, z0, z0))
              val () =
                let
                  fun scan e =
                    if e >= m then ()
                    else
                      let val {src, dst, capacity, unitCost} = Vector.sub (arcs, e)
                      in
                        if src <> dst andalso IntInf.> (capacity, z0) then
                          (Array.update (nonLoopIdx, e, DynArray.length nonLoopArcs);
                           DynArray.push (nonLoopArcs, (src, dst, capacity, unitCost)))
                        else ();
                        scan (e + 1)
                      end
                in scan 0 end
              val kOrig = DynArray.length nonLoopArcs

              (* Build (nodeCount + 2)-vertex feasibility / max-flow network with S = nodeCount, T = nodeCount + 1 *)
              val superS = nodeCount
              val superT = nodeCount + 1
              val feasArcsDyn = DynArray.new (Int.max (8, kOrig + nodeCount),
                {src = 0, dst = 0, capacity = z0})
              val () =
                let
                  fun addOrig i =
                    if i >= kOrig then ()
                    else
                      let val (u, v, c, _) = DynArray.sub (nonLoopArcs, i)
                      in
                        DynArray.push (feasArcsDyn, {src = u, dst = v, capacity = c});
                        addOrig (i + 1)
                      end
                in addOrig 0 end
              val posSupplySum = ref z0
              val auxMeta = DynArray.new (Int.max (4, nodeCount), (0, 0, z0))
              val () =
                let
                  fun addSup u =
                    if u >= nodeCount then ()
                    else
                      let val s = Vector.sub (supply, u)
                      in
                        if IntInf.> (s, z0) then
                          (posSupplySum := IntInf.+ (!posSupplySum, s);
                           DynArray.push (feasArcsDyn, {src = superS, dst = u, capacity = s});
                           DynArray.push (auxMeta, (superS, u, s)))
                        else if IntInf.< (s, z0) then
                          let val dem = IntInf.~ s
                          in
                            DynArray.push (feasArcsDyn, {src = u, dst = superT, capacity = dem});
                            DynArray.push (auxMeta, (u, superT, dem))
                          end
                        else ();
                        addSup (u + 1)
                      end
                in addSup 0 end
              val feasArcsVec = DynArray.toVector feasArcsDyn
              val {maxFlow = feasFlow, arcFlows = feasArcFlows, ...} =
                runPushRelabelCore (nodeCount + 2, feasArcsVec, superS, superT)
            in
              if not allowMaxFlow andalso feasFlow <> !posSupplySum then
                {status = Infeasible, totalCost = z0, arcFlows = zeroFlows, potentials = zeroPots}
              else
                let
                  val (csNodes, csArcsVec) =
                    if not allowMaxFlow then
                      (* Balanced exact case: run cost-scaling on original n nodes *)
                      let
                        val v = Vector.tabulate (kOrig, fn i =>
                          let
                            val (u, dst, c, uc) = DynArray.sub (nonLoopArcs, i)
                            val f0 = Vector.sub (feasArcFlows, i)
                          in
                            (u, dst, c, uc, f0)
                          end)
                      in
                        (nodeCount, v)
                      end
                    else
                      (* allowMaxFlow = true (SolveMaxFlowWithMinCost):
                         keep S and T with supply[S] = feasFlow, supply[T] = -feasFlow,
                         and zero-cost supply/demand arcs S->u / u->T so any optimal
                         maximum-value flow among all sources/sinks is chosen! *)
                      let
                        val kAux = DynArray.length auxMeta
                        val totalArcs = kOrig + kAux
                        val v = Vector.tabulate (totalArcs, fn i =>
                          if i < kOrig then
                            let
                              val (u, dst, c, uc) = DynArray.sub (nonLoopArcs, i)
                              val f0 = Vector.sub (feasArcFlows, i)
                            in
                              (u, dst, c, uc, f0)
                            end
                          else
                            let
                              val (u, dst, c) = DynArray.sub (auxMeta, i - kOrig)
                              val f0 = Vector.sub (feasArcFlows, i)
                            in
                              (u, dst, c, z0, f0)
                            end)
                      in
                        (nodeCount + 2, v)
                      end

                  val {ok, flows = csFlows, potentials = csPots} =
                    solveBalancedCostScaling (csNodes, csArcsVec)
                in
                  if not ok then
                    {status = BadCostRange, totalCost = z0, arcFlows = zeroFlows, potentials = zeroPots}
                  else
                    let
                      val finalFlows = Vector.tabulate (m, fn e =>
                        let val idx = Array.sub (nonLoopIdx, e)
                        in
                          if idx >= 0 then Vector.sub (csFlows, idx)
                          else
                            let val {src, dst, capacity, unitCost} = Vector.sub (arcs, e)
                            in
                              if src = dst andalso IntInf.> (capacity, z0) andalso IntInf.< (unitCost, z0) then
                                capacity
                              else z0
                            end
                        end)
                      val totalCost =
                        let
                          fun sumC (e, acc) =
                            if e >= m then acc
                            else
                              let
                                val uc = #unitCost (Vector.sub (arcs, e))
                                val fl = Vector.sub (finalFlows, e)
                              in
                                sumC (e + 1, IntInf.+ (acc, IntInf.* (uc, fl)))
                              end
                        in
                          sumC (0, z0)
                        end
                      val baseP = Vector.sub (csPots, 0)
                      val finalPots = Vector.tabulate (nodeCount, fn u =>
                        IntInf.- (Vector.sub (csPots, u), baseP))
                    in
                      {
                        status = Optimal,
                        totalCost = totalCost,
                        arcFlows = finalFlows,
                        potentials = finalPots
                      }
                    end
                end
            end
        end
    end

  (* ---- Exact Flow Feasibility Verifier ---- *)

  fun isFeasibleFlow {nodeCount, arcs, source, sink, arcFlows} : bool =
    let
      val m = Vector.length arcs
      val () =
        if nodeCount < 0 then
          GraphError.fail (GraphError.InvalidArgument, "negative nodeCount")
        else ()
      val () = checkNode (nodeCount, source)
      val () = checkNode (nodeCount, sink)
      val () =
        if source = sink then
          GraphError.fail (GraphError.InvalidArgument, "source and sink must be distinct")
        else ()
      val () =
        if Vector.length arcFlows <> m then
          GraphError.fail (GraphError.InvalidArgument,
            "arcFlows length does not match arcs length")
        else ()
      val () =
        Vector.app (fn {src, dst, capacity} =>
          (checkNode (nodeCount, src);
           checkNode (nodeCount, dst);
           if IntInf.< (capacity, z0) then
             GraphError.fail (GraphError.InvalidArgument, "negative arc capacity")
           else ())) arcs
      val balance = Array.array (nodeCount, z0)
      fun checkArcs e =
        if e >= m then true
        else
          let
            val {src, dst, capacity} = Vector.sub (arcs, e)
            val f = Vector.sub (arcFlows, e)
          in
            if IntInf.< (f, z0) orelse IntInf.> (f, capacity) then false
            else
              (Array.update (balance, src, IntInf.- (Array.sub (balance, src), f));
               Array.update (balance, dst, IntInf.+ (Array.sub (balance, dst), f));
               checkArcs (e + 1))
          end
      fun checkCons u =
        if u >= nodeCount then true
        else if u = source orelse u = sink then checkCons (u + 1)
        else Array.sub (balance, u) = z0 andalso checkCons (u + 1)
    in
      checkArcs 0 andalso checkCons 0
    end
end
