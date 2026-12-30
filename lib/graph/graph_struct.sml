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

  type cycle = {
    nodes : node_id list,
    edges : edge_id list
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
                    val withLoops = List.foldl (fn (u, acc) =>
                      List.foldl (fn (lt, a2) =>
                        SpPendant {leaf = u, attach = u, edge = lt, rest = a2}) acc (Array.sub (loopAt, u)))
                      withPendants compVerts
                  in
                    SOME withLoops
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
          val freeClasses = DynArray.new (k + 4, 0)
          val nextCid = ref 1
          val headClass = ref 0

          fun allocClass () =
            case DynArray.pop freeClasses of
              SOME c =>
                (Array.update (cHead, c, ~1);
                 Array.update (cTail, c, ~1);
                 Array.update (cPrev, c, ~1);
                 Array.update (cNext, c, ~1);
                 Array.update (cSplitStamp, c, ~1);
                 Array.update (cNewClass, c, ~1);
                 c)
            | NONE =>
                let val nc = !nextCid
                in nextCid := nc + 1; nc end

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
              Array.update (cNext, c, ~1);
              Array.update (cHead, c, ~1);
              Array.update (cTail, c, ~1);
              Array.update (cSplitStamp, c, ~1);
              Array.update (cNewClass, c, ~1);
              DynArray.push (freeClasses, c)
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
                                let val nc = allocClass ()
                                in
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
            | SOME (sVal, dVal, u) =>
                if Array.sub (colors, u) >= 0
                   orelse sVal <> Array.sub (sat, u)
                   orelse dVal <> Array.sub (uncolDeg, u)
                then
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
                              else
                                PriorityQueue.push (pq, (Array.sub (sat, v), nd, v))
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

  (* ---- Minimum Cycle Basis & Vismara Relevant Cycles ---- *)

  type weighted_simple = {
    numActive : int,
    denseToNode : node_id vector,
    mSimple : int,
    sEdgeU : int vector,
    sEdgeV : int vector,
    sEdgeW : real vector,
    sEdgeOrig : edge_id vector,
    adj : (int * int) vector array,
    allUnitWeights : bool
  }

  fun buildWeightedSimple (vw : GraphCsr.view) : weighted_simple =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val nodeToDense = Array.array (n, ~1)
      val activeDyn = DynArray.new (Int.max (4, n), 0)
      fun collectNodes u =
        if u >= n then ()
        else
          (if GraphCsr.viewHasNode (vw, u) then
             (Array.update (nodeToDense, u, DynArray.length activeDyn);
              DynArray.push (activeDyn, u))
           else ();
           collectNodes (u + 1))
      val () = collectNodes 0
      val denseToNode = DynArray.toVector activeDyn
      val numActive = Vector.length denseToNode

      val rawDyn = DynArray.new (Int.max (8, m), (0, 0, 0.0, 0))
      fun scanEdges e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let
               val w = GraphCsr.viewEdgeWeight (vw, e)
               val () =
                 if not (Real.isFinite w) orelse w < 0.0 then
                   GraphError.fail (GraphError.InvalidArgument,
                     "cycle basis requires non-negative finite edge weights")
                 else ()
               val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
             in
               if u <> v then
                 let
                   val du = Array.sub (nodeToDense, u)
                   val dv = Array.sub (nodeToDense, v)
                   val a = Int.min (du, dv)
                   val b = Int.max (du, dv)
                 in
                   DynArray.push (rawDyn, (a, b, w, e))
                 end
               else ()
             end
           else ();
           scanEdges (e + 1))
      val () = scanEdges 0

      val rawArr = Array.tabulate (DynArray.length rawDyn, fn i => DynArray.sub (rawDyn, i))
      val () = ArraySort.sort (fn ((a1, b1, w1, e1), (a2, b2, w2, e2)) =>
        case Int.compare (a1, a2) of
          EQUAL =>
            (case Int.compare (b1, b2) of
               EQUAL =>
                 (case Real.compare (w1, w2) of
                    EQUAL => Int.compare (e1, e2)
                  | ow => ow)
             | ob => ob)
        | oa => oa) rawArr

      val rawLen = Array.length rawArr
      val suDyn = DynArray.new (Int.max (4, rawLen), 0)
      val svDyn = DynArray.new (Int.max (4, rawLen), 0)
      val swDyn = DynArray.new (Int.max (4, rawLen), 1.0)
      val soDyn = DynArray.new (Int.max (4, rawLen), 0)
      val unitRef = ref true
      fun dedup (i, prevA, prevB) =
        if i >= rawLen then ()
        else
          let val (a, b, w, e) = Array.sub (rawArr, i)
          in
            if a = prevA andalso b = prevB then dedup (i + 1, prevA, prevB)
            else
              (DynArray.push (suDyn, a);
               DynArray.push (svDyn, b);
               DynArray.push (swDyn, w);
               DynArray.push (soDyn, e);
               if not (Real.== (w, 1.0)) then unitRef := false else ();
               dedup (i + 1, a, b))
          end
      val () = dedup (0, ~1, ~1)

      val sEdgeU = DynArray.toVector suDyn
      val sEdgeV = DynArray.toVector svDyn
      val sEdgeW = DynArray.toVector swDyn
      val sEdgeOrig = DynArray.toVector soDyn
      val mSimple = Vector.length sEdgeU

      val adjList = Array.array (numActive, [])
      fun addAdj ei =
        if ei >= mSimple then ()
        else
          let
            val a = Vector.sub (sEdgeU, ei)
            val b = Vector.sub (sEdgeV, ei)
          in
            Array.update (adjList, a, (b, ei) :: Array.sub (adjList, a));
            Array.update (adjList, b, (a, ei) :: Array.sub (adjList, b));
            addAdj (ei + 1)
          end
      val () = addAdj 0
      val adj = Array.tabulate (numActive, fn u =>
        Vector.fromList (ListSort.sort (fn ((x, _), (y, _)) => Int.compare (x, y))
          (Array.sub (adjList, u))))
    in
      {
        numActive = numActive,
        denseToNode = denseToNode,
        mSimple = mSimple,
        sEdgeU = sEdgeU,
        sEdgeV = sEdgeV,
        sEdgeW = sEdgeW,
        sEdgeOrig = sEdgeOrig,
        adj = adj,
        allUnitWeights = !unitRef
      }
    end

  fun extractBlocks (ws : weighted_simple) : int * int list list =
    let
      val n = #numActive ws
      val m = #mSimple ws
      val adj = #adj ws
      val dfn = Array.array (n, ~1)
      val low = Array.array (n, ~1)
      val timer = ref 0
      val numComp = ref 0
      val edgeStack = DynArray.new (Int.max (8, Int.min (m, 64)), 0)
      val dfsStack = DynArray.new (Int.max (8, Int.min (n, 64)), (0, ~1, 0))
      val blocks = ref []

      fun popBlockTo targetEdge =
        let
          fun loop acc =
            case DynArray.pop edgeStack of
              NONE => acc
            | SOME e =>
                if e = targetEdge then e :: acc
                else loop (e :: acc)
          val blk = loop []
        in
          if List.length blk >= 3 then blocks := blk :: !blocks else ()
        end

      fun runDfs () =
        if DynArray.isEmpty dfsStack then ()
        else
          let
            val topIdx = DynArray.length dfsStack - 1
            val (u, pEdge, idx) = DynArray.sub (dfsStack, topIdx)
            val nbrs = Array.sub (adj, u)
          in
            if idx >= Vector.length nbrs then
              (ignore (DynArray.pop dfsStack);
               if not (DynArray.isEmpty dfsStack) then
                 let
                   val pIdx = DynArray.length dfsStack - 1
                   val (p, _, _) = DynArray.sub (dfsStack, pIdx)
                   val lowU = Array.sub (low, u)
                   val () = if lowU < Array.sub (low, p) then Array.update (low, p, lowU) else ()
                 in
                   if lowU >= Array.sub (dfn, p) then popBlockTo pEdge else ()
                 end
               else ();
               runDfs ())
            else
              let
                val () = DynArray.update (dfsStack, topIdx, (u, pEdge, idx + 1))
                val (v, e) = Vector.sub (nbrs, idx)
              in
                if e = pEdge then runDfs ()
                else if Array.sub (dfn, v) < 0 then
                  let val t = !timer
                  in
                    timer := t + 1;
                    DynArray.push (edgeStack, e);
                    Array.update (dfn, v, t);
                    Array.update (low, v, t);
                    DynArray.push (dfsStack, (v, e, 0));
                    runDfs ()
                  end
                else
                  (if Array.sub (dfn, v) < Array.sub (dfn, u) then
                     (DynArray.push (edgeStack, e);
                      if Array.sub (dfn, v) < Array.sub (low, u) then
                        Array.update (low, u, Array.sub (dfn, v))
                      else ())
                   else ();
                   runDfs ())
              end
          end

      fun scanRoots r =
        if r >= n then ()
        else
          (if Array.sub (dfn, r) < 0 then
             let val t = !timer
             in
               numComp := !numComp + 1;
               timer := t + 1;
               Array.update (dfn, r, t);
               Array.update (low, r, t);
               DynArray.push (dfsStack, (r, ~1, 0));
               runDfs ()
             end
           else ();
           scanRoots (r + 1))
      val () = scanRoots 0
    in
      (!numComp, List.rev (!blocks))
    end

  type block_graph = {
    nB : int,
    mB : int,
    rankB : int,
    bNodeOrig : node_id vector,
    bEdgeU : int vector,
    bEdgeV : int vector,
    bEdgeW : real vector,
    bEdgeOrig : edge_id vector,
    bAdj : (int * int) vector array,
    allUnitWeights : bool
  }

  fun buildBlockGraph (ws : weighted_simple, blkEdges : int list, stamp : int array, blkId : int) : block_graph =
    let
      val sEdgeU = #sEdgeU ws
      val sEdgeV = #sEdgeV ws
      val sEdgeW = #sEdgeW ws
      val sEdgeOrig = #sEdgeOrig ws
      val denseToNode = #denseToNode ws

      val vertsDyn = DynArray.new (List.length blkEdges + 1, 0)
      val () = List.app (fn ei =>
        let
          val u = Vector.sub (sEdgeU, ei)
          val v = Vector.sub (sEdgeV, ei)
        in
          if Array.sub (stamp, u) <> blkId then
            (Array.update (stamp, u, blkId); DynArray.push (vertsDyn, u))
          else ();
          if Array.sub (stamp, v) <> blkId then
            (Array.update (stamp, v, blkId); DynArray.push (vertsDyn, v))
          else ()
        end) blkEdges

      val vertsArr = Array.tabulate (DynArray.length vertsDyn, fn i => DynArray.sub (vertsDyn, i))
      val () = ArraySort.sort Int.compare vertsArr
      val nB = Array.length vertsArr
      val bNodeOrig = Vector.tabulate (nB, fn i => Vector.sub (denseToNode, Array.sub (vertsArr, i)))

      val bsearch = fn target =>
        let
          fun go (lo, hi) =
            let val mid = (lo + hi) div 2
                val x = Array.sub (vertsArr, mid)
            in
              if x = target then mid
              else if x < target then go (mid + 1, hi)
              else go (lo, mid - 1)
            end
        in
          go (0, nB - 1)
        end

      val sortedEdges = ListSort.sort Int.compare blkEdges
      val mB = List.length sortedEdges
      val buArr = Array.array (mB, 0)
      val bvArr = Array.array (mB, 0)
      val bwArr = Array.array (mB, 1.0)
      val boArr = Array.array (mB, 0)
      val adjList = Array.array (nB, [])
      val () =
        let
          fun fill (_, []) = ()
            | fill (bi, ei :: rest) =
                let
                  val u = bsearch (Vector.sub (sEdgeU, ei))
                  val v = bsearch (Vector.sub (sEdgeV, ei))
                  val a = Int.min (u, v)
                  val b = Int.max (u, v)
                in
                  Array.update (buArr, bi, a);
                  Array.update (bvArr, bi, b);
                  Array.update (bwArr, bi, Vector.sub (sEdgeW, ei));
                  Array.update (boArr, bi, Vector.sub (sEdgeOrig, ei));
                  Array.update (adjList, a, (b, bi) :: Array.sub (adjList, a));
                  Array.update (adjList, b, (a, bi) :: Array.sub (adjList, b));
                  fill (bi + 1, rest)
                end
        in
          fill (0, sortedEdges)
        end
      val bAdj = Array.tabulate (nB, fn u =>
        Vector.fromList (ListSort.sort (fn ((x, _), (y, _)) => Int.compare (x, y))
          (Array.sub (adjList, u))))
    in
      {
        nB = nB,
        mB = mB,
        rankB = mB - nB + 1,
        bNodeOrig = bNodeOrig,
        bEdgeU = Array.vector buArr,
        bEdgeV = Array.vector bvArr,
        bEdgeW = Array.vector bwArr,
        bEdgeOrig = Array.vector boArr,
        bAdj = bAdj,
        allUnitWeights = #allUnitWeights ws
      }
    end

  (* ---- 31-bit-safe Word32 GF(2) bitset Gaussian elimination ---- *)

  val zero32 = Word32.fromInt 0
  val one32 = Word32.fromInt 1

  fun toggleBit (arr : Word32.word array, k : int) : unit =
    let
      val idx = k div 32
      val mask = Word32.<< (one32, Word.fromInt (k mod 32))
    in
      Array.update (arr, idx, Word32.xorb (Array.sub (arr, idx), mask))
    end

  fun ctz32 (w0 : Word32.word) : int =
    let
      val n = ref 0
      val w = ref w0
    in
      if Word32.andb (!w, Word32.fromInt 65535) = zero32 then
        (n := !n + 16; w := Word32.>> (!w, 0w16))
      else ();
      if Word32.andb (!w, Word32.fromInt 255) = zero32 then
        (n := !n + 8; w := Word32.>> (!w, 0w8))
      else ();
      if Word32.andb (!w, Word32.fromInt 15) = zero32 then
        (n := !n + 4; w := Word32.>> (!w, 0w4))
      else ();
      if Word32.andb (!w, Word32.fromInt 3) = zero32 then
        (n := !n + 2; w := Word32.>> (!w, 0w2))
      else ();
      if Word32.andb (!w, one32) = zero32 then n := !n + 1 else ();
      !n
    end

  fun gf2Reduce (pivots : Word32.word array option array,
                 wordsPerVec : int,
                 v : Word32.word array,
                 insertFlag : bool) : bool =
    let
      val w = Array.tabulate (wordsPerVec, fn i => Array.sub (v, i))
      fun xorRow (pRow : Word32.word array, startWi : int) =
        let
          fun lp j =
            if j >= wordsPerVec then ()
            else
              (Array.update (w, j, Word32.xorb (Array.sub (w, j), Array.sub (pRow, j)));
               lp (j + 1))
        in
          lp startWi
        end
      fun scanWord wi =
        if wi >= wordsPerVec then false
        else
          let val wordVal = Array.sub (w, wi)
          in
            if wordVal = zero32 then scanWord (wi + 1)
            else
              let val col = wi * 32 + ctz32 wordVal
              in
                case Array.sub (pivots, col) of
                  SOME pRow => (xorRow (pRow, wi); scanWord wi)
                | NONE =>
                    (if insertFlag then Array.update (pivots, col, SOME w) else ();
                     true)
              end
          end
    in
      scanWord 0
    end

  fun canonicalCycle (bg : block_graph, bNodes : int list, bEdges : int list) : cycle =
    let
      val bNodeOrig = #bNodeOrig bg
      val bEdgeOrig = #bEdgeOrig bg
      val origNodes = Vector.fromList (List.map (fn u => Vector.sub (bNodeOrig, u)) bNodes)
      val origEdges = Vector.fromList (List.map (fn e => Vector.sub (bEdgeOrig, e)) bEdges)
      val k = Vector.length origNodes
      fun findMin (i, bestI, bestVal) =
        if i >= k then bestI
        else
          let val x = Vector.sub (origNodes, i)
          in
            if x < bestVal then findMin (i + 1, i, x)
            else findMin (i + 1, bestI, bestVal)
          end
      val minIdx = findMin (1, 0, Vector.sub (origNodes, 0))
      val prevIdx = (minIdx + k - 1) mod k
      val nextIdx = (minIdx + 1) mod k
    in
      if Vector.sub (origNodes, nextIdx) <= Vector.sub (origNodes, prevIdx) then
        {
          nodes = List.tabulate (k, fn t => Vector.sub (origNodes, (minIdx + t) mod k)),
          edges = List.tabulate (k, fn t => Vector.sub (origEdges, (minIdx + t) mod k))
        }
      else
        {
          nodes = List.tabulate (k, fn t => Vector.sub (origNodes, (minIdx + k - t) mod k)),
          edges = List.tabulate (k, fn t => Vector.sub (origEdges, (minIdx + k - t - 1) mod k))
        }
    end

  fun compareCycles (c1 : cycle, c2 : cycle) : order =
    case Int.compare (List.length (#nodes c1), List.length (#nodes c2)) of
      EQUAL =>
        (case List.collate Int.compare (#nodes c1, #nodes c2) of
           EQUAL => List.collate Int.compare (#edges c1, #edges c2)
         | oc => oc)
    | ol => ol

  type spt_info = {
    dist : real array,
    hops : int array,
    parentNode : int array,
    parentEdge : int array,
    rootChild : int array,
    visitOrder : int vector
  }

  fun computeSpt (bg : block_graph, r : int) : spt_info =
    let
      val nB = #nB bg
      val bAdj = #bAdj bg
      val bEdgeW = #bEdgeW bg
      val dist = Array.array (nB, Real.posInf)
      val hops = Array.array (nB, ~1)
      val parentNode = Array.array (nB, ~1)
      val parentEdge = Array.array (nB, ~1)
      val rootChild = Array.array (nB, ~1)
      val visitDyn = DynArray.new (nB, 0)
    in
      if #allUnitWeights bg then
        let
          val () = Array.update (dist, r, 0.0)
          val () = Array.update (hops, r, 0)
          val () = Array.update (rootChild, r, r)
          val () = DynArray.push (visitDyn, r)
          fun bfs i =
            if i >= DynArray.length visitDyn then ()
            else
              let
                val u = DynArray.sub (visitDyn, i)
                val hu = Array.sub (hops, u)
                val rcU = Array.sub (rootChild, u)
                val nbrs = Array.sub (bAdj, u)
                val dLen = Vector.length nbrs
                fun relax j =
                  if j >= dLen then ()
                  else
                    let val (v, ei) = Vector.sub (nbrs, j)
                    in
                      if Array.sub (hops, v) < 0 then
                        let val nh = hu + 1
                        in
                          Array.update (hops, v, nh);
                          Array.update (dist, v, Real.fromInt nh);
                          Array.update (parentNode, v, u);
                          Array.update (parentEdge, v, ei);
                          Array.update (rootChild, v, if u = r then v else rcU);
                          DynArray.push (visitDyn, v)
                        end
                      else ();
                      relax (j + 1)
                    end
              in
                relax 0;
                bfs (i + 1)
              end
          val () = bfs 0
        in
          {
            dist = dist,
            hops = hops,
            parentNode = parentNode,
            parentEdge = parentEdge,
            rootChild = rootChild,
            visitOrder = DynArray.toVector visitDyn
          }
        end
      else
        let
          val settled = Array.array (nB, false)
          fun cmpQ ((d1, h1, v1), (d2, h2, v2)) =
            case Real.compare (d1, d2) of
              EQUAL =>
                (case Int.compare (h1, h2) of
                   EQUAL => Int.compare (v1, v2)
                 | oh => oh)
            | od => od
          val pq = PriorityQueue.new cmpQ
          val () = Array.update (dist, r, 0.0)
          val () = Array.update (hops, r, 0)
          val () = Array.update (rootChild, r, r)
          val () = PriorityQueue.push (pq, (0.0, 0, r))
          fun dijk () =
            case PriorityQueue.pop pq of
              NONE => ()
            | SOME (d, h, u) =>
                if Array.sub (settled, u) then dijk ()
                else
                  let
                    val () = Array.update (settled, u, true)
                    val () = DynArray.push (visitDyn, u)
                    val rcU = Array.sub (rootChild, u)
                    val nbrs = Array.sub (bAdj, u)
                    val dLen = Vector.length nbrs
                    fun relax j =
                      if j >= dLen then ()
                      else
                        let
                          val (v, ei) = Vector.sub (nbrs, j)
                        in
                          if not (Array.sub (settled, v)) then
                            let
                              val nd = d + Vector.sub (bEdgeW, ei)
                              val nh = h + 1
                              val dv = Array.sub (dist, v)
                              val hv = Array.sub (hops, v)
                            in
                              if nd < dv orelse (Real.== (nd, dv) andalso (hv < 0 orelse nh < hv)) then
                                (Array.update (dist, v, nd);
                                 Array.update (hops, v, nh);
                                 Array.update (parentNode, v, u);
                                 Array.update (parentEdge, v, ei);
                                 Array.update (rootChild, v, if u = r then v else rcU);
                                 PriorityQueue.push (pq, (nd, nh, v)))
                              else ()
                            end
                          else ();
                          relax (j + 1)
                        end
                  in
                    relax 0;
                    dijk ()
                  end
          val () = dijk ()
        in
          {
            dist = dist,
            hops = hops,
            parentNode = parentNode,
            parentEdge = parentEdge,
            rootChild = rootChild,
            visitOrder = DynArray.toVector visitDyn
          }
        end
    end

  fun solveBlockMcb (bg : block_graph) : cycle list =
    let
      val nB = #nB bg
      val mB = #mB bg
      val rankB = #rankB bg
      val bEdgeU = #bEdgeU bg
      val bEdgeV = #bEdgeV bg
      val bEdgeW = #bEdgeW bg
      val wordsPerVec = (mB + 31) div 32
      val keepTrees = nB <= 1500
      val sptOptArr = Array.array (if keepTrees then nB else 0, NONE)

      val candsDyn = DynArray.new (Int.max (16, Int.min (nB * mB, 4096)), (0.0, 0, 0, 0))
      fun genRoot r =
        if r >= nB then ()
        else
          let
            val spt = computeSpt (bg, r)
            val () = if keepTrees then Array.update (sptOptArr, r, SOME spt) else ()
            val dist = #dist spt
            val hops = #hops spt
            val parentEdge = #parentEdge spt
            val rootChild = #rootChild spt
            fun checkEdge ei =
              if ei >= mB then ()
              else
                let
                  val u = Vector.sub (bEdgeU, ei)
                  val v = Vector.sub (bEdgeV, ei)
                in
                  if Array.sub (parentEdge, u) <> ei
                     andalso Array.sub (parentEdge, v) <> ei
                     andalso Array.sub (rootChild, u) <> Array.sub (rootChild, v)
                  then
                    let
                      val wC = Array.sub (dist, u) + Vector.sub (bEdgeW, ei) + Array.sub (dist, v)
                      val hC = Array.sub (hops, u) + 1 + Array.sub (hops, v)
                    in
                      DynArray.push (candsDyn, (wC, hC, r, ei))
                    end
                  else ();
                  checkEdge (ei + 1)
                end
          in
            checkEdge 0;
            genRoot (r + 1)
          end
      val () = genRoot 0

      val candsArr = Array.tabulate (DynArray.length candsDyn, fn i => DynArray.sub (candsDyn, i))
      val () = ArraySort.sort (fn ((w1, h1, r1, e1), (w2, h2, r2, e2)) =>
        case Real.compare (w1, w2) of
          EQUAL =>
            (case Int.compare (h1, h2) of
               EQUAL =>
                 (case Int.compare (r1, r2) of
                    EQUAL => Int.compare (e1, e2)
                  | orr => orr)
             | oh => oh)
        | ow => ow) candsArr

      val pivots = Array.array (mB, NONE)
      val basisCount = ref 0
      val selected = ref []
      val numCands = Array.length candsArr

      fun getSpt r =
        if keepTrees then valOf (Array.sub (sptOptArr, r))
        else computeSpt (bg, r)

      fun testCands i =
        if i >= numCands orelse !basisCount >= rankB then ()
        else
          let
            val (_, _, r, ei) = Array.sub (candsArr, i)
            val spt = getSpt r
            val pNode = #parentNode spt
            val pEdge = #parentEdge spt
            val u = Vector.sub (bEdgeU, ei)
            val v = Vector.sub (bEdgeV, ei)
            val bv = Array.array (wordsPerVec, zero32)
            val () = toggleBit (bv, ei)
            fun walkMark cur =
              if cur = r then ()
              else (toggleBit (bv, Array.sub (pEdge, cur)); walkMark (Array.sub (pNode, cur)))
            val () = walkMark u
            val () = walkMark v
          in
            if gf2Reduce (pivots, wordsPerVec, bv, true) then
              let
                fun walkUp (cur, nAcc, eAcc) =
                  if cur = r then (r :: nAcc, eAcc)
                  else walkUp (Array.sub (pNode, cur), cur :: nAcc, Array.sub (pEdge, cur) :: eAcc)
                val (uNodes, uEdges) = walkUp (u, [], [])
                fun walkDown (cur, nAcc, eAcc) =
                  if cur = r then (List.rev nAcc, List.rev eAcc)
                  else walkDown (Array.sub (pNode, cur), cur :: nAcc, Array.sub (pEdge, cur) :: eAcc)
                val (vNodes, vEdges) = walkDown (v, [], [])
                val cyc = canonicalCycle (bg, uNodes @ vNodes, uEdges @ (ei :: vEdges))
              in
                selected := cyc :: !selected;
                basisCount := !basisCount + 1
              end
            else ();
            testCands (i + 1)
          end
      val () = testCands 0
    in
      !selected
    end

  fun minimumCycleBasis (vw : GraphCsr.view) : {cycles : cycle list, rank : int} =
    let
      val ws = buildWeightedSimple vw
      val numActive = #numActive ws
      val mSimple = #mSimple ws
      val (numComp, blocks) = extractBlocks ws
      val rank = mSimple - numActive + numComp
    in
      if rank <= 0 then {cycles = [], rank = 0}
      else
        let
          val stamp = Array.array (numActive, ~1)
          fun solveAll ([], _, acc) = acc
            | solveAll (blk :: rest, blkId, acc) =
                let
                  val bg = buildBlockGraph (ws, blk, stamp, blkId)
                  val bCycles = solveBlockMcb bg
                in
                  solveAll (rest, blkId + 1, bCycles @ acc)
                end
          val allCycles = ListSort.sort compareCycles (solveAll (blocks, 0, []))
        in
          {cycles = allCycles, rank = rank}
        end
    end

  datatype vismara_proto =
      ProtoEven of {
        weight : real,
        root : int,
        x : int,
        p1 : int,
        e1 : int,
        p2 : int,
        e2 : int,
        bv : Word32.word array
      }
    | ProtoOdd of {
        weight : real,
        root : int,
        p : int,
        q : int,
        e : int,
        bv : Word32.word array
      }

  fun protoWeight (ProtoEven {weight, ...}) = weight
    | protoWeight (ProtoOdd {weight, ...}) = weight

  fun protoRoot (ProtoEven {root, ...}) = root
    | protoRoot (ProtoOdd {root, ...}) = root

  fun protoBv (ProtoEven {bv, ...}) = bv
    | protoBv (ProtoOdd {bv, ...}) = bv

  fun buildReachablePredsGe (bg : block_graph, r : int)
      : spt_info * (int * int) list array * bool array * int array * int array * int array =
    let
      val nB = #nB bg
      val bAdj = #bAdj bg
      val bEdgeW = #bEdgeW bg
      val unitW = #allUnitWeights bg
      val spt = computeSpt (bg, r)
      val dist = #dist spt
      val hops = #hops spt
      val visitOrder = #visitOrder spt

      val predsGe = Array.array (nB, [])
      val reachGe = Array.array (nB, false)
      val treePNode = Array.array (nB, ~1)
      val treePEdge = Array.array (nB, ~1)
      val rootChildGe = Array.array (nB, ~1)

      val () = Array.update (reachGe, r, true)
      val () = Array.update (rootChildGe, r, r)

      fun fillPreds v =
        if v >= nB then ()
        else
          let val dv = Array.sub (dist, v)
          in
            if Real.isFinite dv then
              let
                val hv = Array.sub (hops, v)
                val nbrs = Array.sub (bAdj, v)
                val dLen = Vector.length nbrs
                val tol = 1.0e~12 * dv
                fun scan (j, acc) =
                  if j < 0 then acc
                  else
                    let val (u, ei) = Vector.sub (nbrs, j)
                    in
                      if u >= r andalso Real.isFinite (Array.sub (dist, u)) then
                        let
                          val du = Array.sub (dist, u)
                          val hu = Array.sub (hops, u)
                          val ok =
                            if unitW then hu + 1 = hv
                            else
                              let val w = Vector.sub (bEdgeW, ei)
                              in Real.abs (du + w - dv) <= tol andalso (w > 0.0 orelse hu + 1 = hv)
                              end
                        in
                          scan (j - 1, if ok then (u, ei) :: acc else acc)
                        end
                      else scan (j - 1, acc)
                    end
              in
                Array.update (predsGe, v, scan (dLen - 1, []))
              end
            else ();
            fillPreds (v + 1)
          end
      val () = fillPreds (r + 1)

      val vLen = Vector.length visitOrder
      fun propReach idx =
        if idx >= vLen then ()
        else
          let val v = Vector.sub (visitOrder, idx)
          in
            if v > r then
              let
                val filt = List.filter (fn (u, _) => Array.sub (reachGe, u)) (Array.sub (predsGe, v))
              in
                Array.update (predsGe, v, filt);
                case filt of
                  (u0, e0) :: _ =>
                    (Array.update (reachGe, v, true);
                     Array.update (treePNode, v, u0);
                     Array.update (treePEdge, v, e0);
                     Array.update (rootChildGe, v, if u0 = r then v else Array.sub (rootChildGe, u0)))
                | [] => ()
              end
            else ();
            propReach (idx + 1)
          end
      val () = propReach 0
    in
      (spt, predsGe, reachGe, treePNode, treePEdge, rootChildGe)
    end

  fun enumeratePathsToRoot (predsGe : (int * int) list array,
                            startNode : int,
                            root : int,
                            blocked : bool array,
                            onPath : int list * int list -> unit) : unit =
    if startNode = root then onPath ([root], [])
    else
      let
        val stack = DynArray.new (16, (0, Vector.fromList [], 0, [], []))
        val () = Array.update (blocked, startNode, true)
        val () = DynArray.push (stack, (startNode, Vector.fromList (Array.sub (predsGe, startNode)), 0, [startNode], []))
        fun step () =
          if DynArray.isEmpty stack then ()
          else
            let
              val topIdx = DynArray.length stack - 1
              val (u, pVec, idx, pNodes, pEdges) = DynArray.sub (stack, topIdx)
            in
              if idx >= Vector.length pVec then
                (ignore (DynArray.pop stack);
                 Array.update (blocked, u, false);
                 step ())
              else
                let
                  val () = DynArray.update (stack, topIdx, (u, pVec, idx + 1, pNodes, pEdges))
                  val (prev, ei) = Vector.sub (pVec, idx)
                in
                  if prev = root then
                    (onPath (root :: pNodes, ei :: pEdges);
                     step ())
                  else if not (Array.sub (blocked, prev)) then
                    (Array.update (blocked, prev, true);
                     DynArray.push (stack, (prev, Vector.fromList (Array.sub (predsGe, prev)), 0,
                                            prev :: pNodes, ei :: pEdges));
                     step ())
                  else step ()
                end
            end
      in
        step ()
      end

  fun solveBlockRelevant (bg : block_graph) : cycle list =
    let
      val nB = #nB bg
      val mB = #mB bg
      val rankB = #rankB bg
      val bEdgeU = #bEdgeU bg
      val bEdgeV = #bEdgeV bg
      val bEdgeW = #bEdgeW bg
      val unitW = #allUnitWeights bg
      val wordsPerVec = (mB + 31) div 32

      val protosDyn = DynArray.new (Int.max (16, Int.min (nB * mB, 4096)),
        ProtoOdd {weight = 0.0, root = 0, p = 0, q = 0, e = 0, bv = Array.array (0, zero32)})

      fun collectRoot r =
        if r >= nB then ()
        else
          let
            val (spt, predsGe, reachGe, treePNode, treePEdge, rootChildGe) =
              buildReachablePredsGe (bg, r)
            val dist = #dist spt
            val hops = #hops spt

            fun buildBv (a, b, extraEdges) =
              let
                val bv = Array.array (wordsPerVec, zero32)
                val () = List.app (fn ei => toggleBit (bv, ei)) extraEdges
                fun walk cur =
                  if cur = r then ()
                  else (toggleBit (bv, Array.sub (treePEdge, cur)); walk (Array.sub (treePNode, cur)))
              in
                walk a;
                walk b;
                bv
              end

            fun scanEven x =
              if x >= nB then ()
              else
                (if Array.sub (reachGe, x) then
                   let
                     val ps = Array.sub (predsGe, x)
                     fun pairs [] = ()
                       | pairs ((p1, e1) :: rest) =
                           let
                             val rc1 = Array.sub (rootChildGe, p1)
                             fun inner [] = ()
                               | inner ((p2, e2) :: rs) =
                                   (if rc1 <> Array.sub (rootChildGe, p2) then
                                      let
                                        val wSum = Array.sub (dist, p1) + Vector.sub (bEdgeW, e1)
                                                   + Vector.sub (bEdgeW, e2) + Array.sub (dist, p2)
                                      in
                                        DynArray.push (protosDyn, ProtoEven {
                                          weight = wSum,
                                          root = r,
                                          x = x,
                                          p1 = p1,
                                          e1 = e1,
                                          p2 = p2,
                                          e2 = e2,
                                          bv = buildBv (p1, p2, [e1, e2])
                                        })
                                      end
                                    else ();
                                    inner rs)
                           in
                             inner rest;
                             pairs rest
                           end
                   in
                     pairs ps
                   end
                 else ();
                 scanEven (x + 1))

            fun scanOdd ei =
              if ei >= mB then ()
              else
                let
                  val p = Vector.sub (bEdgeU, ei)
                  val q = Vector.sub (bEdgeV, ei)
                in
                  if p >= r andalso q > r
                     andalso Array.sub (reachGe, p) andalso Array.sub (reachGe, q)
                     andalso Array.sub (rootChildGe, p) <> Array.sub (rootChildGe, q)
                  then
                    let
                      val dp = Array.sub (dist, p)
                      val dq = Array.sub (dist, q)
                      val w = Vector.sub (bEdgeW, ei)
                      val tol = if unitW then 0.5 else 1.0e~12 * (dp + dq + w)
                      val isStrictOdd =
                        (dp + tol < dq + w andalso dq + tol < dp + w)
                        orelse (Real.== (w, 0.0)
                                andalso Real.abs (dp - dq) <= tol
                                andalso Array.sub (hops, p) = Array.sub (hops, q))
                    in
                      if isStrictOdd then
                        DynArray.push (protosDyn, ProtoOdd {
                          weight = dp + w + dq,
                          root = r,
                          p = p,
                          q = q,
                          e = ei,
                          bv = buildBv (p, q, [ei])
                        })
                      else ()
                    end
                  else ();
                  scanOdd (ei + 1)
                end
          in
            scanEven (r + 1);
            scanOdd 0;
            collectRoot (r + 1)
          end
      val () = collectRoot 0

      val protosArr = Array.tabulate (DynArray.length protosDyn, fn i => DynArray.sub (protosDyn, i))
      val () = ArraySort.sort (fn (a, b) => Real.compare (protoWeight a, protoWeight b)) protosArr
      val numProtos = Array.length protosArr

      val pivots = Array.array (mB, NONE)
      val basisSize = ref 0
      val keptDyn = DynArray.new (Int.max (8, rankB),
        ProtoOdd {weight = 0.0, root = 0, p = 0, q = 0, e = 0, bv = Array.array (0, zero32)})

      fun processGroups i =
        if i >= numProtos orelse !basisSize >= rankB then ()
        else
          let
            val w0 = protoWeight (Array.sub (protosArr, i))
            val grpTol = if unitW then 0.5 else 1.0e~11 * w0
            fun findEnd j =
              if j >= numProtos then j
              else if protoWeight (Array.sub (protosArr, j)) - w0 <= grpTol then findEnd (j + 1)
              else j
            val jEnd = findEnd (i + 1)
            val indep = ref []
            fun testLoop k =
              if k >= jEnd then ()
              else
                let val pr = Array.sub (protosArr, k)
                in
                  if gf2Reduce (pivots, wordsPerVec, protoBv pr, false) then
                    (indep := pr :: !indep; DynArray.push (keptDyn, pr))
                  else ();
                  testLoop (k + 1)
                end
            val () = testLoop i
            val () = List.app (fn pr =>
              if !basisSize < rankB then
                if gf2Reduce (pivots, wordsPerVec, protoBv pr, true) then
                  basisSize := !basisSize + 1
                else ()
              else ()) (List.rev (!indep))
          in
            processGroups jEnd
          end
      val () = processGroups 0

      val keptArr = Array.tabulate (DynArray.length keptDyn, fn i => DynArray.sub (keptDyn, i))
      val () = ArraySort.sort (fn (a, b) => Int.compare (protoRoot a, protoRoot b)) keptArr
      val numKept = Array.length keptArr
      val blocked = Array.array (nB, false)
      val cyclesAcc = ref []

      fun expandGroups i =
        if i >= numKept then ()
        else
          let
            val r = protoRoot (Array.sub (keptArr, i))
            val (_, predsGe, _, _, _, _) = buildReachablePredsGe (bg, r)
            fun findEnd j =
              if j >= numKept then j
              else if protoRoot (Array.sub (keptArr, j)) = r then findEnd (j + 1)
              else j
            val jEnd = findEnd (i + 1)
            fun expandOne k =
              if k >= jEnd then ()
              else
                (case Array.sub (keptArr, k) of
                   ProtoEven {x, p1, e1, p2, e2, ...} =>
                     (Array.update (blocked, x, true);
                      enumeratePathsToRoot (predsGe, p1, r, blocked, fn (p1Nodes, p1Edges) =>
                        enumeratePathsToRoot (predsGe, p2, r, blocked, fn (p2Nodes, p2Edges) =>
                          let
                            val p2NodesRev = List.rev (List.tl p2Nodes)
                            val p2EdgesRev = List.rev p2Edges
                            val cyc = canonicalCycle (bg,
                              p1Nodes @ (x :: p2NodesRev),
                              p1Edges @ (e1 :: e2 :: p2EdgesRev))
                          in
                            cyclesAcc := cyc :: !cyclesAcc
                          end));
                      Array.update (blocked, x, false))
                 | ProtoOdd {p, q, e, ...} =>
                     enumeratePathsToRoot (predsGe, p, r, blocked, fn (p1Nodes, p1Edges) =>
                       enumeratePathsToRoot (predsGe, q, r, blocked, fn (p2Nodes, p2Edges) =>
                         let
                           val p2NodesRev = List.rev (List.tl p2Nodes)
                           val p2EdgesRev = List.rev p2Edges
                           val cyc = canonicalCycle (bg,
                             p1Nodes @ p2NodesRev,
                             p1Edges @ (e :: p2EdgesRev))
                         in
                           cyclesAcc := cyc :: !cyclesAcc
                         end));
                 expandOne (k + 1))
          in
            expandOne i;
            expandGroups jEnd
          end
      val () = expandGroups 0
    in
      !cyclesAcc
    end

  fun relevantCycles (vw : GraphCsr.view) : {cycles : cycle list, mcbRank : int} =
    let
      val ws = buildWeightedSimple vw
      val numActive = #numActive ws
      val mSimple = #mSimple ws
      val (numComp, blocks) = extractBlocks ws
      val rank = mSimple - numActive + numComp
    in
      if rank <= 0 then {cycles = [], mcbRank = 0}
      else
        let
          val stamp = Array.array (numActive, ~1)
          fun solveAll ([], _, acc) = acc
            | solveAll (blk :: rest, blkId, acc) =
                let
                  val bg = buildBlockGraph (ws, blk, stamp, blkId)
                  val bCycles = solveBlockRelevant bg
                in
                  solveAll (rest, blkId + 1, bCycles @ acc)
                end
          val allCycles = ListSort.sortUnique compareCycles (solveAll (blocks, 0, []))
        in
          {cycles = allCycles, mcbRank = rank}
        end
    end
end
