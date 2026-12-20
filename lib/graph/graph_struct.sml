(* Structural graph classes and decompositions: series-parallel recognition,
   chordal PEO/LexBFS/MCS, vertex and edge coloring, cliques, cover, and MIS.

   Implements: GRAPH_STRUCT *)
structure GraphStruct :> GRAPH_STRUCT =
struct
  type node_id = GraphCsr.node_id
  type edge_id = GraphCsr.edge_id

  datatype sp_tree =
      SpEmpty
    | SpVertex of node_id
    | SpLeaf of {edge : edge_id, src : node_id, dst : node_id}
    | SpSeries of {junction : node_id, left : sp_tree, right : sp_tree}
    | SpParallel of {u : node_id, v : node_id, branches : sp_tree list}
    | SpPendant of {leaf : node_id, attach : node_id, edge : sp_tree, rest : sp_tree}
    | SpComponent of sp_tree list

  datatype sp_result =
      SeriesParallel of sp_tree
    | NotSeriesParallel

  type chordal_result = {
    isChordal : bool,
    peo : node_id list option,
    nonChordalWitness : (node_id * node_id * node_id) option
  }

  type vertex_coloring = {
    numColors : int,
    colors : int vector
  }

  type edge_coloring = {
    numColors : int,
    edgeColors : int vector
  }

  (* ---- Shared simple undirected CSR builder over active nodes/edges ---- *)

  type simple_undir = {
    n : int,
    activeNodes : node_id vector,
    isActive : bool array,
    adj : int vector array,
    deg : int array
  }

  fun buildSimpleUndir (vw : GraphCsr.view) : simple_undir =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val isActive = Array.tabulate (n, fn u => GraphCsr.viewHasNode (vw, u))
      val activeDyn = DynArray.new (Int.max (4, n), 0)
      fun collectNodes u =
        if u >= n then ()
        else
          (if Array.sub (isActive, u) then DynArray.push (activeDyn, u) else ();
           collectNodes (u + 1))
      val () = collectNodes 0
      val activeNodes = DynArray.toVector activeDyn

      (* Collect half-edges (u, v) ignoring self-loops *)
      val degRaw = Array.array (n, 0)
      val visPairs = DynArray.new (Int.max (8, m), (0, 0))
      fun scanEdges e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
             in
               if u <> v then
                 (DynArray.push (visPairs, (u, v));
                  Array.update (degRaw, u, Array.sub (degRaw, u) + 1);
                  Array.update (degRaw, v, Array.sub (degRaw, v) + 1))
               else ()
             end
           else ();
           scanEdges (e + 1))
      val () = scanEdges 0

      val rawBuckets = Array.array (n, [])
      val numPairs = DynArray.length visPairs
      fun fillRaw i =
        if i >= numPairs then ()
        else
          let val (u, v) = DynArray.sub (visPairs, i)
          in
            Array.update (rawBuckets, u, v :: Array.sub (rawBuckets, u));
            Array.update (rawBuckets, v, u :: Array.sub (rawBuckets, v));
            fillRaw (i + 1)
          end
      val () = fillRaw 0

      val stamp = Array.array (n, ~1)
      val adj = Array.array (n, Vector.fromList [])
      val deg = Array.array (n, 0)
      fun dedup u =
        if u >= n then ()
        else
          let
            val raw = Array.sub (rawBuckets, u)
          in
            if null raw then ()
            else
              let
                val acc = DynArray.new (List.length raw, 0)
                fun go [] = ()
                  | go (v :: vs) =
                      (if Array.sub (stamp, v) <> u then
                         (Array.update (stamp, v, u);
                          DynArray.push (acc, v))
                       else ();
                       go vs)
                val () = go raw
                val vec = DynArray.toVector acc
              in
                Array.update (adj, u, vec);
                Array.update (deg, u, Vector.length vec)
              end;
            dedup (u + 1)
          end
      val () = dedup 0
    in
      {n = n, activeNodes = activeNodes, isActive = isActive, adj = adj, deg = deg}
    end

  (* ---- Series-Parallel Recognition & SP-tree ---- *)

  fun collapseParallel (u : int, v : int, ts : sp_tree list) : sp_tree =
    case ts of
      [t] => t
    | _ =>
        let
          val a = Int.min (u, v)
          val b = Int.max (u, v)
        in
          SpParallel {u = a, v = b, branches = List.rev ts}
        end

  fun reduceSpComponent (n : int,
                         compVerts : int list,
                         nbrInit : sp_tree list IntMap.map array,
                         loopAt : sp_tree list array,
                         allowPendant : bool,
                         fixedA : int,
                         fixedB : int) : sp_tree option =
    let
      val numComp = List.length compVerts
    in
      if numComp = 0 then SOME SpEmpty
      else if numComp = 1 then
        let
          val u = hd compVerts
          val base = SpVertex u
          val wrapped = List.foldl (fn (lt, acc) =>
            SpPendant {leaf = u, attach = u, edge = lt, rest = acc}) base (Array.sub (loopAt, u))
        in
          SOME wrapped
        end
      else
        let
          (* Collapse any initial parallel edges *)
          val nbrs = Array.tabulate (n, fn u =>
            IntMap.mapi (fn (v, ts) => collapseParallel (u, v, ts)) (Array.sub (nbrInit, u)))
          val alive = Array.array (n, false)
          val () = List.app (fn u => Array.update (alive, u, true)) compVerts
          val remCount = ref numComp
          val q = DynArray.new (numComp, 0)
          val inQ = Array.array (n, false)
          fun canReduce u =
            u <> fixedA andalso u <> fixedB
            andalso Array.sub (alive, u)
            andalso (let val d = IntMap.size (Array.sub (nbrs, u))
                     in d = 2 orelse (allowPendant andalso d = 1) end)
          val () = List.app (fn u =>
            if canReduce u then (Array.update (inQ, u, true); DynArray.push (q, u)) else ()) compVerts

          val pendantStack = ref []

          fun step idx =
            if !remCount <= 2 orelse idx >= DynArray.length q then ()
            else
              let
                val u = DynArray.sub (q, idx)
                val () = Array.update (inQ, u, false)
              in
                if not (Array.sub (alive, u)) orelse u = fixedA orelse u = fixedB then
                  step (idx + 1)
                else
                  let
                    val mu = Array.sub (nbrs, u)
                    val d = IntMap.size mu
                  in
                    if d = 1 andalso allowPendant then
                      case IntMap.toList mu of
                        [(v, t)] =>
                          (Array.update (alive, u, false);
                           Array.update (nbrs, u, IntMap.empty);
                           Array.update (nbrs, v, IntMap.remove (Array.sub (nbrs, v), u));
                           remCount := !remCount - 1;
                           pendantStack := (u, v, t) :: !pendantStack;
                           if canReduce v andalso not (Array.sub (inQ, v)) then
                             (Array.update (inQ, v, true); DynArray.push (q, v))
                           else ();
                           step (idx + 1))
                      | _ => step (idx + 1)
                    else if d = 2 then
                      case IntMap.toList mu of
                        [(a, tA), (b, tB)] =>
                          let
                            val tSeries = SpSeries {junction = u, left = tA, right = tB}
                            val () = Array.update (alive, u, false)
                            val () = Array.update (nbrs, u, IntMap.empty)
                            val () = remCount := !remCount - 1
                            val ma0 = IntMap.remove (Array.sub (nbrs, a), u)
                            val mb0 = IntMap.remove (Array.sub (nbrs, b), u)
                            val tMerged =
                              case IntMap.find (ma0, b) of
                                SOME tExist =>
                                  SpParallel {u = Int.min (a, b), v = Int.max (a, b), branches = [tExist, tSeries]}
                              | NONE => tSeries
                          in
                            Array.update (nbrs, a, IntMap.insert (ma0, b, tMerged));
                            Array.update (nbrs, b, IntMap.insert (mb0, a, tMerged));
                            if canReduce a andalso not (Array.sub (inQ, a)) then
                              (Array.update (inQ, a, true); DynArray.push (q, a))
                            else ();
                            if canReduce b andalso not (Array.sub (inQ, b)) then
                              (Array.update (inQ, b, true); DynArray.push (q, b))
                            else ();
                            step (idx + 1)
                          end
                      | _ => step (idx + 1)
                    else step (idx + 1)
                  end
              end
          val () = step 0
        in
          if !remCount > 2 then NONE
          else
            let
              val survivors = List.filter (fn u => Array.sub (alive, u)) compVerts
            in
              case survivors of
                [a, b] =>
                  (case IntMap.find (Array.sub (nbrs, a), b) of
                     NONE => NONE
                   | SOME core =>
                       let
                         val withPendants = List.foldl (fn ((leaf, attach, eTree), acc) =>
                           SpPendant {leaf = leaf, attach = attach, edge = eTree, rest = acc})
                           core (!pendantStack)
                         val withLoops = List.foldl (fn (u, acc) =>
                           List.foldl (fn (lt, a2) =>
                             SpPendant {leaf = u, attach = u, edge = lt, rest = a2}) acc (Array.sub (loopAt, u)))
                           withPendants compVerts
                       in
                         SOME withLoops
                       end)
              | [a] =>
                  let
                    val base = SpVertex a
                    val withPendants = List.foldl (fn ((leaf, attach, eTree), acc) =>
                      SpPendant {leaf = leaf, attach = attach, edge = eTree, rest = acc})
                      base (!pendantStack)
                  in
                    SOME withPendants
                  end
              | _ => NONE
            end
        end
    end

  fun seriesParallel (vw : GraphCsr.view) : sp_result =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val isActive = Array.tabulate (n, fn u => GraphCsr.viewHasNode (vw, u))
      val activeVerts =
        let
          fun f (u, acc) =
            if u < 0 then acc
            else if Array.sub (isActive, u) then f (u - 1, u :: acc)
            else f (u - 1, acc)
        in f (n - 1, []) end
    in
      if null activeVerts then SeriesParallel SpEmpty
      else
        let
          val nbrInit = Array.array (n, IntMap.empty)
          val loopAt = Array.array (n, [])
          fun addEdge e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (vw, e) then
                 let
                   val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                   val leaf = SpLeaf {edge = e, src = u, dst = v}
                 in
                   if u = v then
                     Array.update (loopAt, u, leaf :: Array.sub (loopAt, u))
                   else
                     let
                       val prevU = case IntMap.find (Array.sub (nbrInit, u), v) of SOME l => l | NONE => []
                       val prevV = case IntMap.find (Array.sub (nbrInit, v), u) of SOME l => l | NONE => []
                     in
                       Array.update (nbrInit, u, IntMap.insert (Array.sub (nbrInit, u), v, leaf :: prevU));
                       Array.update (nbrInit, v, IntMap.insert (Array.sub (nbrInit, v), u, leaf :: prevV))
                     end
                 end
               else ();
               addEdge (e + 1))
          val () = addEdge 0

          (* Split into connected components iteratively *)
          val vis = Array.array (n, false)
          val q = DynArray.new (Int.min (n, 64), 0)
          fun collectComps ([], acc) = List.rev acc
            | collectComps (u0 :: rest, acc) =
                if Array.sub (vis, u0) then collectComps (rest, acc)
                else
                  let
                    val () = DynArray.clear q
                    val () = Array.update (vis, u0, true)
                    val () = DynArray.push (q, u0)
                    fun bfs i =
                      if i >= DynArray.length q then ()
                      else
                        let val u = DynArray.sub (q, i)
                        in
                          IntMap.appi (fn (v, _) =>
                            if not (Array.sub (vis, v)) then
                              (Array.update (vis, v, true); DynArray.push (q, v))
                            else ()) (Array.sub (nbrInit, u));
                          bfs (i + 1)
                        end
                    val () = bfs 0
                  in
                    collectComps (rest, DynArray.toList q :: acc)
                  end
          val comps = collectComps (activeVerts, [])
          fun solveComps ([], acc) =
                let val ts = List.rev acc
                in
                  case ts of
                    [t] => SeriesParallel t
                  | _ => SeriesParallel (SpComponent ts)
                end
            | solveComps (c :: cs, acc) =
                case reduceSpComponent (n, c, nbrInit, loopAt, true, ~1, ~1) of
                  NONE => NotSeriesParallel
                | SOME t => solveComps (cs, t :: acc)
        in
          solveComps (comps, [])
        end
    end

  fun twoTerminalSeriesParallel (vw : GraphCsr.view, s : node_id, t : node_id) : sp_tree option =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val () =
        if s < 0 orelse s >= n orelse not (GraphCsr.viewHasNode (vw, s)) then
          GraphError.fail (GraphError.InvalidNode, "invalid terminal s")
        else if t < 0 orelse t >= n orelse not (GraphCsr.viewHasNode (vw, t)) then
          GraphError.fail (GraphError.InvalidNode, "invalid terminal t")
        else ()
    in
      if s = t then NONE
      else
        let
          val nbrInit = Array.array (n, IntMap.empty)
          val loopAt = Array.array (n, [])
          val hasLoop = ref false
          val activeCount = ref 0
          fun countAct u =
            if u >= n then ()
            else (if GraphCsr.viewHasNode (vw, u) then activeCount := !activeCount + 1 else ();
                  countAct (u + 1))
          val () = countAct 0
          fun addEdge e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (vw, e) then
                 let
                   val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                   val leaf = SpLeaf {edge = e, src = u, dst = v}
                 in
                   if u = v then hasLoop := true
                   else
                     let
                       val prevU = case IntMap.find (Array.sub (nbrInit, u), v) of SOME l => l | NONE => []
                       val prevV = case IntMap.find (Array.sub (nbrInit, v), u) of SOME l => l | NONE => []
                     in
                       Array.update (nbrInit, u, IntMap.insert (Array.sub (nbrInit, u), v, leaf :: prevU));
                       Array.update (nbrInit, v, IntMap.insert (Array.sub (nbrInit, v), u, leaf :: prevV))
                     end
                 end
               else ();
               addEdge (e + 1))
          val () = addEdge 0
        in
          if !hasLoop then NONE
          else
            let
              val vis = Array.array (n, false)
              val q = DynArray.new (Int.min (n, 64), 0)
              val () = Array.update (vis, s, true)
              val () = DynArray.push (q, s)
              fun bfs i =
                if i >= DynArray.length q then ()
                else
                  let val u = DynArray.sub (q, i)
                  in
                    IntMap.appi (fn (v, _) =>
                      if not (Array.sub (vis, v)) then
                        (Array.update (vis, v, true); DynArray.push (q, v))
                      else ()) (Array.sub (nbrInit, u));
                    bfs (i + 1)
                  end
              val () = bfs 0
            in
              if not (Array.sub (vis, t)) orelse DynArray.length q <> !activeCount then NONE
              else reduceSpComponent (n, DynArray.toList q, nbrInit, loopAt, false, s, t)
            end
        end
    end

  (* ---- LexBFS & MCS & Chordal PEO ---- *)

  fun lexBfs (vw : GraphCsr.view) : node_id list =
    let
      val su = buildSimpleUndir vw
      val n = #n su
      val activeNodes = #activeNodes su
      val k = Vector.length activeNodes
      val adj = #adj su
    in
      if k = 0 then []
      else
        let
          (* Partition-refinement doubly-linked classes *)
          val maxClasses = 2 * k + 4
          val vPrev = Array.array (n, ~1)
          val vNext = Array.array (n, ~1)
          val vClass = Array.array (n, 0)
          val doneFlag = Array.array (n, false)

          val cHead = Array.array (maxClasses, ~1)
          val cTail = Array.array (maxClasses, ~1)
          val cPrev = Array.array (maxClasses, ~1)
          val cNext = Array.array (maxClasses, ~1)
          val cSplitStamp = Array.array (maxClasses, ~1)
          val cNewClass = Array.array (maxClasses, ~1)
          val nextCid = ref 1
          val headClass = ref 0

          (* Put all active vertices in class 0 in ascending order *)
          fun initVerts i =
            if i >= k then ()
            else
              let
                val u = Vector.sub (activeNodes, i)
                val pv = if i = 0 then ~1 else Vector.sub (activeNodes, i - 1)
                val nx = if i = k - 1 then ~1 else Vector.sub (activeNodes, i + 1)
              in
                Array.update (vPrev, u, pv);
                Array.update (vNext, u, nx);
                Array.update (vClass, u, 0);
                initVerts (i + 1)
              end
          val () = initVerts 0
          val () = Array.update (cHead, 0, Vector.sub (activeNodes, 0))
          val () = Array.update (cTail, 0, Vector.sub (activeNodes, k - 1))

          fun removeClass c =
            let
              val pv = Array.sub (cPrev, c)
              val nx = Array.sub (cNext, c)
            in
              if pv >= 0 then Array.update (cNext, pv, nx)
              else headClass := nx;
              if nx >= 0 then Array.update (cPrev, nx, pv) else ();
              Array.update (cPrev, c, ~1);
              Array.update (cNext, c, ~1)
            end

          fun insertClassBefore (newC, c) =
            let val pv = Array.sub (cPrev, c)
            in
              Array.update (cPrev, newC, pv);
              Array.update (cNext, newC, c);
              Array.update (cPrev, c, newC);
              if pv >= 0 then Array.update (cNext, pv, newC)
              else headClass := newC
            end

          fun removeFromClass (u, c) =
            let
              val pv = Array.sub (vPrev, u)
              val nx = Array.sub (vNext, u)
            in
              if pv >= 0 then Array.update (vNext, pv, nx)
              else Array.update (cHead, c, nx);
              if nx >= 0 then Array.update (vPrev, nx, pv)
              else Array.update (cTail, c, pv);
              Array.update (vPrev, u, ~1);
              Array.update (vNext, u, ~1);
              if Array.sub (cHead, c) < 0 then removeClass c else ()
            end

          fun appendToClass (u, c) =
            let val tl = Array.sub (cTail, c)
            in
              Array.update (vClass, u, c);
              Array.update (vPrev, u, tl);
              Array.update (vNext, u, ~1);
              if tl >= 0 then Array.update (vNext, tl, u)
              else Array.update (cHead, c, u);
              Array.update (cTail, c, u)
            end

          fun loop (stepNum, acc) =
            let val hc = !headClass
            in
              if hc < 0 then List.rev acc
              else
                let
                  val u = Array.sub (cHead, hc)
                  val () = removeFromClass (u, hc)
                  val () = Array.update (doneFlag, u, true)
                  val nbrs = Array.sub (adj, u)
                  val dLen = Vector.length nbrs
                  fun refine j =
                    if j >= dLen then ()
                    else
                      let val w = Vector.sub (nbrs, j)
                      in
                        if not (Array.sub (doneFlag, w)) then
                          let
                            val c = Array.sub (vClass, w)
                            val targetC =
                              if Array.sub (cSplitStamp, c) = stepNum then
                                Array.sub (cNewClass, c)
                              else
                                let val nc = !nextCid
                                in
                                  nextCid := nc + 1;
                                  Array.update (cSplitStamp, c, stepNum);
                                  Array.update (cNewClass, c, nc);
                                  insertClassBefore (nc, c);
                                  nc
                                end
                          in
                            removeFromClass (w, c);
                            appendToClass (w, targetC)
                          end
                        else ();
                        refine (j + 1)
                      end
                in
                  refine 0;
                  loop (stepNum + 1, u :: acc)
                end
            end
        in
          loop (0, [])
        end
    end

  fun mcsOrder (vw : GraphCsr.view) : node_id list =
    let
      val su = buildSimpleUndir vw
      val n = #n su
      val activeNodes = #activeNodes su
      val k = Vector.length activeNodes
      val adj = #adj su
    in
      if k = 0 then []
      else
        let
          val weight = Array.array (n, 0)
          val doneFlag = Array.array (n, false)
          val bHead = Array.array (k + 1, ~1)
          val bPrev = Array.array (n, ~1)
          val bNext = Array.array (n, ~1)
          val maxW = ref 0

          (* Insert in reverse so head of bucket 0 is least node_id *)
          fun initBuckets i =
            if i < 0 then ()
            else
              let
                val u = Vector.sub (activeNodes, i)
                val oldH = Array.sub (bHead, 0)
              in
                Array.update (bNext, u, oldH);
                Array.update (bPrev, u, ~1);
                if oldH >= 0 then Array.update (bPrev, oldH, u) else ();
                Array.update (bHead, 0, u);
                initBuckets (i - 1)
              end
          val () = initBuckets (k - 1)

          fun removeBucket (u, w) =
            let
              val pv = Array.sub (bPrev, u)
              val nx = Array.sub (bNext, u)
            in
              if pv >= 0 then Array.update (bNext, pv, nx)
              else Array.update (bHead, w, nx);
              if nx >= 0 then Array.update (bPrev, nx, pv) else ()
            end

          fun pushBucket (u, w) =
            let val oldH = Array.sub (bHead, w)
            in
              Array.update (bNext, u, oldH);
              Array.update (bPrev, u, ~1);
              if oldH >= 0 then Array.update (bPrev, oldH, u) else ();
              Array.update (bHead, w, u)
            end

          fun loop (rem, acc) =
            if rem <= 0 then List.rev acc
            else
              let
                fun findMax () =
                  if !maxW > 0 andalso Array.sub (bHead, !maxW) < 0 then
                    (maxW := !maxW - 1; findMax ())
                  else ()
                val () = findMax ()
                val mw = !maxW
                val u = Array.sub (bHead, mw)
                val () = removeBucket (u, mw)
                val () = Array.update (doneFlag, u, true)
                val nbrs = Array.sub (adj, u)
                val dLen = Vector.length nbrs
                fun upd j =
                  if j >= dLen then ()
                  else
                    let val v = Vector.sub (nbrs, j)
                    in
                      if not (Array.sub (doneFlag, v)) then
                        let
                          val wv = Array.sub (weight, v)
                          val nw = wv + 1
                        in
                          removeBucket (v, wv);
                          Array.update (weight, v, nw);
                          pushBucket (v, nw);
                          if nw > !maxW then maxW := nw else ()
                        end
                      else ();
                      upd (j + 1)
                    end
              in
                upd 0;
                loop (rem - 1, u :: acc)
              end
        in
          loop (k, [])
        end
    end

  fun chordalPeq (vw : GraphCsr.view) : chordal_result =
    let
      val su = buildSimpleUndir vw
      val n = #n su
      val adj = #adj su
      val mcs = mcsOrder vw
    in
      if null mcs then
        {isChordal = true, peo = SOME [], nonChordalWitness = NONE}
      else
        let
          val peo = List.rev mcs
          val pos = Array.array (n, ~1)
          fun assignPos (i, []) = ()
            | assignPos (i, v :: vs) = (Array.update (pos, v, i); assignPos (i + 1, vs))
          val () = assignPos (0, peo)

          val queriesAt = Array.array (n, [])
          fun buildQueries [] = ()
            | buildQueries (v :: vs) =
                let
                  val pv = Array.sub (pos, v)
                  val nbrs = Array.sub (adj, v)
                  val dLen = Vector.length nbrs
                  val minW = ref ~1
                  val minPos = ref n
                  val later = ref []
                  fun scan j =
                    if j >= dLen then ()
                    else
                      let
                        val u = Vector.sub (nbrs, j)
                        val pu = Array.sub (pos, u)
                      in
                        if pu > pv then
                          (later := u :: !later;
                           if pu < !minPos then (minPos := pu; minW := u) else ())
                        else ();
                        scan (j + 1)
                      end
                  val () = scan 0
                in
                  if !minW >= 0 then
                    let
                      val w = !minW
                      val others = List.filter (fn u => u <> w) (!later)
                    in
                      if not (null others) then
                        Array.update (queriesAt, w, (v, others) :: Array.sub (queriesAt, w))
                      else ()
                    end
                  else ();
                  buildQueries vs
                end
          val () = buildQueries peo

          val adjStamp = Array.array (n, ~1)
          fun checkPeo [] = NONE
            | checkPeo (w :: ws) =
                let val qs = Array.sub (queriesAt, w)
                in
                  if null qs then checkPeo ws
                  else
                    let
                      val nbrs = Array.sub (adj, w)
                      val dLen = Vector.length nbrs
                      fun mark j =
                        if j >= dLen then ()
                        else (Array.update (adjStamp, Vector.sub (nbrs, j), w); mark (j + 1))
                      val () = mark 0
                      fun checkQs [] = NONE
                        | checkQs ((v, others) :: rest) =
                            case List.find (fn u => Array.sub (adjStamp, u) <> w) others of
                              SOME badU => SOME (v, w, badU)
                            | NONE => checkQs rest
                    in
                      case checkQs qs of
                        SOME wit => SOME wit
                      | NONE => checkPeo ws
                    end
                end
        in
          case checkPeo peo of
            NONE => {isChordal = true, peo = SOME peo, nonChordalWitness = NONE}
          | SOME wit => {isChordal = false, peo = NONE, nonChordalWitness = SOME wit}
        end
    end

  (* ---- Greedy Vertex Coloring: Welsh-Powell & DSATUR ---- *)

  fun welshPowellColor (vw : GraphCsr.view) : vertex_coloring =
    let
      val su = buildSimpleUndir vw
      val n = #n su
      val activeNodes = #activeNodes su
      val adj = #adj su
      val deg = #deg su
      val k = Vector.length activeNodes
      val colors = Array.array (n, ~1)
    in
      if k = 0 then {numColors = 0, colors = Array.vector colors}
      else
        let
          val orderArr = Array.tabulate (k, fn i => Vector.sub (activeNodes, i))
          val () = ArraySort.sort (fn (u, v) =>
            case Int.compare (Array.sub (deg, v), Array.sub (deg, u)) of
              EQUAL => Int.compare (u, v)
            | ord => ord) orderArr
          val orderList = Array.foldr (op ::) [] orderArr

          fun assignColors (c, []) = c
            | assignColors (c, rem) =
                let
                  val uncoloredNext = ref []
                  fun tryPlace [] = ()
                    | tryPlace (u :: us) =
                        let
                          val nbrs = Array.sub (adj, u)
                          val dLen = Vector.length nbrs
                          fun hasC j =
                            if j >= dLen then false
                            else if Array.sub (colors, Vector.sub (nbrs, j)) = c then true
                            else hasC (j + 1)
                        in
                          if hasC 0 then uncoloredNext := u :: !uncoloredNext
                          else Array.update (colors, u, c);
                          tryPlace us
                        end
                in
                  tryPlace rem;
                  assignColors (c + 1, List.rev (!uncoloredNext))
                end
          val numC = assignColors (0, orderList)
        in
          {numColors = numC, colors = Array.vector colors}
        end
    end

  fun dsaturColor (vw : GraphCsr.view) : vertex_coloring =
    let
      val su = buildSimpleUndir vw
      val n = #n su
      val activeNodes = #activeNodes su
      val adj = #adj su
      val deg = #deg su
      val k = Vector.length activeNodes
      val colors = Array.array (n, ~1)
    in
      if k = 0 then {numColors = 0, colors = Array.vector colors}
      else
        let
          val nbrColorSets = Array.array (n, IntSet.empty)
          val sat = Array.array (n, 0)
          val uncolDeg = Array.tabulate (n, fn u => Array.sub (deg, u))
          fun cmpItem ((s1, d1, u1), (s2, d2, u2)) =
            case Int.compare (s2, s1) of
              EQUAL =>
                (case Int.compare (d2, d1) of
                   EQUAL => Int.compare (u1, u2)
                 | o2 => o2)
            | o1 => o1
          val pq = PriorityQueue.new cmpItem
          val () = Vector.app (fn u =>
            PriorityQueue.push (pq, (0, Array.sub (uncolDeg, u), u))) activeNodes

          val usedStamp = Array.array (k + 1, ~1)
          val maxColor = ref ~1
          val stampId = ref 0

          fun loop () =
            case PriorityQueue.pop pq of
              NONE => ()
            | SOME (sVal, _, u) =>
                if Array.sub (colors, u) >= 0 orelse sVal <> Array.sub (sat, u) then
                  loop ()
                else
                  let
                    val sid = !stampId
                    val () = stampId := sid + 1
                    val nbrs = Array.sub (adj, u)
                    val dLen = Vector.length nbrs
                    fun markNbrs j =
                      if j >= dLen then ()
                      else
                        let val c = Array.sub (colors, Vector.sub (nbrs, j))
                        in
                          if c >= 0 then Array.update (usedStamp, c, sid) else ();
                          markNbrs (j + 1)
                        end
                    val () = markNbrs 0
                    fun findFree c =
                      if Array.sub (usedStamp, c) <> sid then c
                      else findFree (c + 1)
                    val chosen = findFree 0
                    val () = Array.update (colors, u, chosen)
                    val () = if chosen > !maxColor then maxColor := chosen else ()
                    fun updNbrs j =
                      if j >= dLen then ()
                      else
                        let val v = Vector.sub (nbrs, j)
                        in
                          if Array.sub (colors, v) < 0 then
                            let
                              val nd = Array.sub (uncolDeg, v) - 1
                              val () = Array.update (uncolDeg, v, nd)
                              val ns = Array.sub (nbrColorSets, v)
                            in
                              if not (IntSet.member (ns, chosen)) then
                                let
                                  val ns' = IntSet.add (ns, chosen)
                                  val newSat = IntSet.size ns'
                                in
                                  Array.update (nbrColorSets, v, ns');
                                  Array.update (sat, v, newSat);
                                  PriorityQueue.push (pq, (newSat, nd, v))
                                end
                              else ()
                            end
                          else ();
                          updNbrs (j + 1)
                        end
                  in
                    updNbrs 0;
                    loop ()
                  end
          val () = loop ()
        in
          {numColors = !maxColor + 1, colors = Array.vector colors}
        end
    end

  (* ---- Vizing <= Delta + 1 Edge Coloring (Misra-Gries) ---- *)

  fun vizingEdgeColor (vw : GraphCsr.view) : edge_coloring =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val edgeColors = Array.array (m, ~1)
      val visEdges = DynArray.new (Int.max (8, m), 0)
      val eu = Array.array (m, 0)
      val ev = Array.array (m, 0)
      val adjPairs = Array.array (n, IntSet.empty)
      val deg = Array.array (n, 0)

      fun scanEdges e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
             in
               if u = v then
                 GraphError.fail (GraphError.InvalidArgument,
                   "vizingEdgeColor requires a simple graph (self-loop found)")
               else if IntSet.member (Array.sub (adjPairs, u), v) then
                 GraphError.fail (GraphError.InvalidArgument,
                   "vizingEdgeColor requires a simple graph (parallel edge found)")
               else
                 (Array.update (adjPairs, u, IntSet.add (Array.sub (adjPairs, u), v));
                  Array.update (adjPairs, v, IntSet.add (Array.sub (adjPairs, v), u));
                  Array.update (eu, e, u);
                  Array.update (ev, e, v);
                  Array.update (deg, u, Array.sub (deg, u) + 1);
                  Array.update (deg, v, Array.sub (deg, v) + 1);
                  DynArray.push (visEdges, e))
             end
           else ();
           scanEdges (e + 1))
      val () = scanEdges 0

      val numVis = DynArray.length visEdges
    in
      if numVis = 0 then {numColors = 0, edgeColors = Array.vector edgeColors}
      else
        let
          val maxDeg = Array.foldl Int.max 0 deg
          val maxColors = maxDeg + 1
          (* Build per-vertex incident edge lists: (nbr, edge_id) *)
          val inc = Array.array (n, [])
          val () = DynArray.app (fn e =>
            let
              val u = Array.sub (eu, e)
              val v = Array.sub (ev, e)
            in
              Array.update (inc, u, (v, e) :: Array.sub (inc, u));
              Array.update (inc, v, (u, e) :: Array.sub (inc, v))
            end) visEdges

          val usedStamp = Array.array (maxColors, ~1)
          val stampCtr = ref 0

          fun freeColorAt (u : int) : int =
            let
              val sid = !stampCtr
              val () = stampCtr := sid + 1
              val () = List.app (fn (_, e) =>
                let val c = Array.sub (edgeColors, e)
                in if c >= 0 then Array.update (usedStamp, c, sid) else ()
                end) (Array.sub (inc, u))
              fun find c =
                if Array.sub (usedStamp, c) <> sid then c
                else find (c + 1)
            in
              find 0
            end

          fun isFreeAt (u : int, c : int) : bool =
            not (List.exists (fn (_, e) => Array.sub (edgeColors, e) = c) (Array.sub (inc, u)))

          fun findEdgeWithColor (u : int, c : int, skipE : int) : (int * int) option =
            List.find (fn (_, e) => e <> skipE andalso Array.sub (edgeColors, e) = c) (Array.sub (inc, u))

          val inFanStamp = Array.array (n, ~1)
          val fanCtr = ref 0

          fun colorOneEdge (e : int) =
            let
              val u = Array.sub (eu, e)
              val v0 = Array.sub (ev, e)
              val fid = !fanCtr
              val () = fanCtr := fid + 1
              val fanVerts = DynArray.new (16, 0)
              val fanEdges = DynArray.new (16, 0)
              val () = Array.update (inFanStamp, v0, fid)
              val () = DynArray.push (fanVerts, v0)
              val () = DynArray.push (fanEdges, e)

              fun extendFan () =
                let
                  val vLast = DynArray.sub (fanVerts, DynArray.length fanVerts - 1)
                  val sid = !stampCtr
                  val () = stampCtr := sid + 1
                  val () = List.app (fn (_, ei) =>
                    let val ci = Array.sub (edgeColors, ei)
                    in if ci >= 0 then Array.update (usedStamp, ci, sid) else ()
                    end) (Array.sub (inc, vLast))
                  fun findNext [] = NONE
                    | findNext ((x, ex) :: rest) =
                        let val cx = Array.sub (edgeColors, ex)
                        in
                          if cx >= 0
                             andalso Array.sub (inFanStamp, x) <> fid
                             andalso Array.sub (usedStamp, cx) <> sid
                          then SOME (x, ex)
                          else findNext rest
                        end
                in
                  case findNext (Array.sub (inc, u)) of
                    NONE => ()
                  | SOME (x, ex) =>
                      (Array.update (inFanStamp, x, fid);
                       DynArray.push (fanVerts, x);
                       DynArray.push (fanEdges, ex);
                       extendFan ())
                end
              val () = extendFan ()
              val kFan = DynArray.length fanVerts - 1
              val vLast = DynArray.sub (fanVerts, kFan)
              val cFree = freeColorAt u
              val dFree = freeColorAt vLast

              val () =
                if not (isFreeAt (u, dFree)) then
                  (* Invert maximal alternating (cFree, dFree) path starting at u with dFree *)
                  let
                    fun invertPath (cur, wantC, replC, prevE) =
                      case findEdgeWithColor (cur, wantC, prevE) of
                        NONE => ()
                      | SOME (nxt, eNxt) =>
                          (Array.update (edgeColors, eNxt, replC);
                           invertPath (nxt, replC, wantC, eNxt))
                  in
                    invertPath (u, dFree, cFree, ~1)
                  end
                else ()

              fun findFirstFreeW i =
                if i >= kFan then kFan
                else if isFreeAt (DynArray.sub (fanVerts, i), dFree) then i
                else findFirstFreeW (i + 1)
              val wIdx = findFirstFreeW 0

              fun rotate i =
                if i >= wIdx then
                  Array.update (edgeColors, DynArray.sub (fanEdges, wIdx), dFree)
                else
                  let
                    val ei = DynArray.sub (fanEdges, i)
                    val en = DynArray.sub (fanEdges, i + 1)
                  in
                    Array.update (edgeColors, ei, Array.sub (edgeColors, en));
                    rotate (i + 1)
                  end
            in
              rotate 0
            end

          val () = DynArray.app colorOneEdge visEdges
          val maxUsed = DynArray.foldl (fn (e, acc) => Int.max (acc, Array.sub (edgeColors, e))) ~1 visEdges
        in
          {numColors = maxUsed + 1, edgeColors = Array.vector edgeColors}
        end
    end

  (* ---- Maximal Cliques: Iterative Tomita Bron-Kerbosch + Degeneracy Ordering ---- *)

  fun maximalCliques (vw : GraphCsr.view) : node_id list list =
    let
      val su = buildSimpleUndir vw
      val n = #n su
      val activeNodes = #activeNodes su
      val adj = #adj su
      val deg = #deg su
      val k = Vector.length activeNodes
    in
      if k = 0 then []
      else
        let
          (* O(V + E) degeneracy ordering *)
          val maxDeg = Array.foldl Int.max 0 deg
          val curDeg = Array.tabulate (n, fn u => Array.sub (deg, u))
          val bHead = Array.array (maxDeg + 1, ~1)
          val bPrev = Array.array (n, ~1)
          val bNext = Array.array (n, ~1)
          val peeled = Array.array (n, false)

          fun initB i =
            if i < 0 then ()
            else
              let
                val u = Vector.sub (activeNodes, i)
                val d = Array.sub (curDeg, u)
                val oldH = Array.sub (bHead, d)
              in
                Array.update (bNext, u, oldH);
                Array.update (bPrev, u, ~1);
                if oldH >= 0 then Array.update (bPrev, oldH, u) else ();
                Array.update (bHead, d, u);
                initB (i - 1)
              end
          val () = initB (k - 1)

          fun remB (u, d) =
            let
              val pv = Array.sub (bPrev, u)
              val nx = Array.sub (bNext, u)
            in
              if pv >= 0 then Array.update (bNext, pv, nx)
              else Array.update (bHead, d, nx);
              if nx >= 0 then Array.update (bPrev, nx, pv) else ()
            end

          fun insB (u, d) =
            let val oldH = Array.sub (bHead, d)
            in
              Array.update (bNext, u, oldH);
              Array.update (bPrev, u, ~1);
              if oldH >= 0 then Array.update (bPrev, oldH, u) else ();
              Array.update (bHead, d, u)
            end

          val degOrder = Array.array (k, 0)
          val degPos = Array.array (n, ~1)
          fun peelLoop (pos, minD) =
            if pos >= k then ()
            else
              let
                fun findMinD d =
                  if d > maxDeg then maxDeg
                  else if Array.sub (bHead, d) >= 0 then d
                  else findMinD (d + 1)
                val d = findMinD minD
                val u = Array.sub (bHead, d)
                val () = remB (u, d)
                val () = Array.update (peeled, u, true)
                val () = Array.update (degOrder, pos, u)
                val () = Array.update (degPos, u, pos)
                val nbrs = Array.sub (adj, u)
                val dLen = Vector.length nbrs
                fun upd j =
                  if j >= dLen then ()
                  else
                    let val v = Vector.sub (nbrs, j)
                    in
                      if not (Array.sub (peeled, v)) then
                        let val dv = Array.sub (curDeg, v)
                        in
                          remB (v, dv);
                          Array.update (curDeg, v, dv - 1);
                          insB (v, dv - 1)
                        end
                      else ();
                      upd (j + 1)
                    end
              in
                upd 0;
                peelLoop (pos + 1, Int.max (0, d - 1))
              end
          val () = peelLoop (0, 0)

          (* Build sorted IntSet adjacency for fast intersection *)
          val adjSets = Array.tabulate (n, fn u =>
            Vector.foldl (fn (v, s) => IntSet.add (s, v)) IntSet.empty (Array.sub (adj, u)))

          val cliquesAcc = ref []

          (* Explicit stack frame: (rList, pSet, xSet, candVec, candIdx) *)
          val stack = DynArray.new (32, ([], IntSet.empty, IntSet.empty, Vector.fromList [], 0))

          fun pushNodeFrame (rList, pSet, xSet) =
            if IntSet.isEmpty pSet andalso IntSet.isEmpty xSet then
              cliquesAcc := ListSort.sort Int.compare rList :: !cliquesAcc
            else if IntSet.isEmpty pSet then ()
            else
              let
                (* Tomita pivot u in P U X maximizing |P /\ N(u)| *)
                val bestU = ref ~1
                val bestSize = ref ~1
                fun considerU u =
                  let val cnt = IntSet.size (IntSet.intersection (pSet, Array.sub (adjSets, u)))
                  in
                    if cnt > !bestSize then (bestSize := cnt; bestU := u) else ()
                  end
                val () = IntSet.app considerU pSet
                val () = IntSet.app considerU xSet
                val candSet = IntSet.difference (pSet, Array.sub (adjSets, !bestU))
                val candVec = Vector.fromList (IntSet.toList candSet)
              in
                if Vector.length candVec > 0 then
                  DynArray.push (stack, (rList, pSet, xSet, candVec, 0))
                else ()
              end

          fun drainStack () =
            if DynArray.isEmpty stack then ()
            else
              let
                val topIdx = DynArray.length stack - 1
                val (rList, pSet, xSet, candVec, cIdx) = DynArray.sub (stack, topIdx)
              in
                if cIdx >= Vector.length candVec then
                  (ignore (DynArray.pop stack); drainStack ())
                else
                  let
                    val v = Vector.sub (candVec, cIdx)
                    val nv = Array.sub (adjSets, v)
                    val pSub = IntSet.intersection (pSet, nv)
                    val xSub = IntSet.intersection (xSet, nv)
                    val pNext = IntSet.remove (pSet, v)
                    val xNext = IntSet.add (xSet, v)
                  in
                    DynArray.update (stack, topIdx, (rList, pNext, xNext, candVec, cIdx + 1));
                    pushNodeFrame (v :: rList, pSub, xSub);
                    drainStack ()
                  end
              end

          fun outerLoop i =
            if i >= k then ()
            else
              let
                val v = Array.sub (degOrder, i)
                val nbrs = Array.sub (adj, v)
                val dLen = Vector.length nbrs
                fun splitPX (j, pAcc, xAcc) =
                  if j >= dLen then (pAcc, xAcc)
                  else
                    let val u = Vector.sub (nbrs, j)
                    in
                      if Array.sub (degPos, u) > i then
                        splitPX (j + 1, IntSet.add (pAcc, u), xAcc)
                      else
                        splitPX (j + 1, pAcc, IntSet.add (xAcc, u))
                    end
                val (p0, x0) = splitPX (0, IntSet.empty, IntSet.empty)
              in
                pushNodeFrame ([v], p0, x0);
                drainStack ();
                outerLoop (i + 1)
              end
          val () = outerLoop 0
        in
          List.rev (!cliquesAcc)
        end
    end

  (* ---- 2-Approximate Vertex Cover & Greedy Maximum Independent Set ---- *)

  fun approxVertexCover (vw : GraphCsr.view) : node_id list =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val covered = Array.array (n, false)
      fun scan e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
             in
               if u = v then
                 Array.update (covered, u, true)
               else if not (Array.sub (covered, u)) andalso not (Array.sub (covered, v)) then
                 (Array.update (covered, u, true);
                  Array.update (covered, v, true))
               else ()
             end
           else ();
           scan (e + 1))
      val () = scan 0
      fun collect (u, acc) =
        if u < 0 then acc
        else if Array.sub (covered, u) then collect (u - 1, u :: acc)
        else collect (u - 1, acc)
    in
      collect (n - 1, [])
    end

  fun greedyIndependentSet (vw : GraphCsr.view) : node_id list =
    let
      val su = buildSimpleUndir vw
      val n = #n su
      val activeNodes = #activeNodes su
      val adj = #adj su
      val deg = #deg su
      val k = Vector.length activeNodes
    in
      if k = 0 then []
      else
        let
          val maxDeg = Array.foldl Int.max 0 deg
          val curDeg = Array.tabulate (n, fn u => Array.sub (deg, u))
          val removed = Array.array (n, false)
          val inMis = Array.array (n, false)
          val bHead = Array.array (maxDeg + 1, ~1)
          val bPrev = Array.array (n, ~1)
          val bNext = Array.array (n, ~1)

          fun initB i =
            if i < 0 then ()
            else
              let
                val u = Vector.sub (activeNodes, i)
                val d = Array.sub (curDeg, u)
                val oldH = Array.sub (bHead, d)
              in
                Array.update (bNext, u, oldH);
                Array.update (bPrev, u, ~1);
                if oldH >= 0 then Array.update (bPrev, oldH, u) else ();
                Array.update (bHead, d, u);
                initB (i - 1)
              end
          val () = initB (k - 1)

          fun remB (u, d) =
            let
              val pv = Array.sub (bPrev, u)
              val nx = Array.sub (bNext, u)
            in
              if pv >= 0 then Array.update (bNext, pv, nx)
              else Array.update (bHead, d, nx);
              if nx >= 0 then Array.update (bPrev, nx, pv) else ()
            end

          fun insB (u, d) =
            let val oldH = Array.sub (bHead, d)
            in
              Array.update (bNext, u, oldH);
              Array.update (bPrev, u, ~1);
              if oldH >= 0 then Array.update (bPrev, oldH, u) else ();
              Array.update (bHead, d, u)
            end

          fun removeVertex x =
            if Array.sub (removed, x) then ()
            else
              let
                val () = Array.update (removed, x, true)
                val () = remB (x, Array.sub (curDeg, x))
                val nbrs = Array.sub (adj, x)
                val dLen = Vector.length nbrs
                fun dec j =
                  if j >= dLen then ()
                  else
                    let val y = Vector.sub (nbrs, j)
                    in
                      if not (Array.sub (removed, y)) then
                        let val dy = Array.sub (curDeg, y)
                        in
                          remB (y, dy);
                          Array.update (curDeg, y, dy - 1);
                          insB (y, dy - 1)
                        end
                      else ();
                      dec (j + 1)
                    end
              in
                dec 0
              end

          fun loop (rem, minD) =
            if rem <= 0 then ()
            else
              let
                fun findMin d =
                  if d > maxDeg then ~1
                  else if Array.sub (bHead, d) >= 0 then d
                  else findMin (d + 1)
                val d = findMin minD
              in
                if d < 0 then ()
                else
                  let
                    val u = Array.sub (bHead, d)
                    val () = Array.update (inMis, u, true)
                    val () = removeVertex u
                    val nbrs = Array.sub (adj, u)
                    val dLen = Vector.length nbrs
                    val removedCount = ref 1
                    fun remNbrs j =
                      if j >= dLen then ()
                      else
                        let val v = Vector.sub (nbrs, j)
                        in
                          if not (Array.sub (removed, v)) then
                            (removeVertex v; removedCount := !removedCount + 1)
                          else ();
                          remNbrs (j + 1)
                        end
                  in
                    remNbrs 0;
                    loop (rem - !removedCount, 0)
                  end
              end
          val () = loop (k, 0)
          fun collect (u, acc) =
            if u < 0 then acc
            else if Array.sub (inMis, u) then collect (u - 1, u :: acc)
            else collect (u - 1, acc)
        in
          collect (n - 1, [])
        end
    end
end
