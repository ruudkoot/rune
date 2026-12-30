(* Iterative O(n) tree, dendrogram, radial (twopi), phylogenetic, balloon,
   and cactus layouts handling forests and cyclic graphs via spanning-tree
   extraction without call-stack recursion.

   Implements: GRAPH_TREE *)
structure GraphTree :> GRAPH_TREE =
struct
  structure G = Geom2d

  datatype tree_mode =
      TidyReingoldTilford
    | Dendrogram
    | RadialTwopi
    | RadialTidy
    | PhylogramRectangular
    | PhylogramCircular
    | Balloon
    | CactusGroup

  datatype orientation =
      TopDown
    | BottomUp
    | LeftRight
    | RightLeft

  datatype edge_routing =
      RouteStraight
    | RouteOrthogonalElbow
    | RouteCurved
    | RouteRadialArc

  datatype non_tree_policy =
      SpanningBfs
    | SpanningDfs
    | StrictTree

  type options = {
    mode : tree_mode,
    orientation : orientation,
    edgeRouting : edge_routing,
    nonTreePolicy : non_tree_policy,
    root : Graph.node_id option,
    compact : bool,
    alignLeaves : bool,
    siblingSepPt : real,
    subtreeSepPt : real,
    levelSepPt : real,
    ringSepPt : real,
    componentGapPt : real,
    startAngleDeg : real,
    sweepDeg : real,
    defaultNodeSize : G.size,
    defaultNodeShape : GraphShape.t,
    nodeSize : Graph.node_id -> G.size,
    nodeShape : Graph.node_id -> GraphShape.t,
    edgeLength : Graph.edge_id -> real,
    nodeHeight : Graph.node_id -> real option,
    limits : GraphVizLimits.limits
  }

  type result = {
    layout : GraphGeom.layout,
    roots : Graph.node_id list,
    treeEdges : Graph.edge_id list,
    nonTreeEdges : Graph.edge_id list,
    maxDepth : int,
    componentCount : int
  }

  val defaultOptions : options = {
    mode = TidyReingoldTilford,
    orientation = TopDown,
    edgeRouting = RouteStraight,
    nonTreePolicy = SpanningBfs,
    root = NONE,
    compact = false,
    alignLeaves = true,
    siblingSepPt = 18.0,
    subtreeSepPt = 24.0,
    levelSepPt = 42.0,
    ringSepPt = 48.0,
    componentGapPt = 36.0,
    startAngleDeg = ~90.0,
    sweepDeg = 360.0,
    defaultNodeSize = {width = 32.0, height = 22.0},
    defaultNodeShape = GraphShape.Box,
    nodeSize = fn _ => {width = 32.0, height = 22.0},
    nodeShape = fn _ => GraphShape.Box,
    edgeLength = fn _ => 1.0,
    nodeHeight = fn _ => NONE,
    limits = GraphVizLimits.defaultLimits
  }

  val defaultDendrogramOptions : options = {
    mode = Dendrogram,
    orientation = TopDown,
    edgeRouting = RouteOrthogonalElbow,
    nonTreePolicy = SpanningBfs,
    root = NONE,
    compact = false,
    alignLeaves = true,
    siblingSepPt = 18.0,
    subtreeSepPt = 22.0,
    levelSepPt = 42.0,
    ringSepPt = 48.0,
    componentGapPt = 36.0,
    startAngleDeg = ~90.0,
    sweepDeg = 360.0,
    defaultNodeSize = {width = 24.0, height = 20.0},
    defaultNodeShape = GraphShape.Box,
    nodeSize = fn _ => {width = 24.0, height = 20.0},
    nodeShape = fn _ => GraphShape.Box,
    edgeLength = fn _ => 1.0,
    nodeHeight = fn _ => NONE,
    limits = GraphVizLimits.defaultLimits
  }

  val defaultRadialOptions : options = {
    mode = RadialTwopi,
    orientation = TopDown,
    edgeRouting = RouteStraight,
    nonTreePolicy = SpanningBfs,
    root = NONE,
    compact = false,
    alignLeaves = true,
    siblingSepPt = 18.0,
    subtreeSepPt = 22.0,
    levelSepPt = 42.0,
    ringSepPt = 52.0,
    componentGapPt = 40.0,
    startAngleDeg = ~90.0,
    sweepDeg = 360.0,
    defaultNodeSize = {width = 24.0, height = 24.0},
    defaultNodeShape = GraphShape.Circle,
    nodeSize = fn _ => {width = 24.0, height = 24.0},
    nodeShape = fn _ => GraphShape.Circle,
    edgeLength = fn _ => 1.0,
    nodeHeight = fn _ => NONE,
    limits = GraphVizLimits.defaultLimits
  }

  val defaultBalloonOptions : options = {
    mode = Balloon,
    orientation = TopDown,
    edgeRouting = RouteStraight,
    nonTreePolicy = SpanningBfs,
    root = NONE,
    compact = false,
    alignLeaves = true,
    siblingSepPt = 16.0,
    subtreeSepPt = 20.0,
    levelSepPt = 38.0,
    ringSepPt = 48.0,
    componentGapPt = 40.0,
    startAngleDeg = 0.0,
    sweepDeg = 360.0,
    defaultNodeSize = {width = 22.0, height = 22.0},
    defaultNodeShape = GraphShape.Circle,
    nodeSize = fn _ => {width = 22.0, height = 22.0},
    nodeShape = fn _ => GraphShape.Circle,
    edgeLength = fn _ => 1.0,
    nodeHeight = fn _ => NONE,
    limits = GraphVizLimits.defaultLimits
  }

  val defaultCactusOptions : options = {
    mode = CactusGroup,
    orientation = TopDown,
    edgeRouting = RouteStraight,
    nonTreePolicy = SpanningBfs,
    root = NONE,
    compact = false,
    alignLeaves = true,
    siblingSepPt = 6.0,
    subtreeSepPt = 10.0,
    levelSepPt = 32.0,
    ringSepPt = 48.0,
    componentGapPt = 40.0,
    startAngleDeg = ~90.0,
    sweepDeg = 360.0,
    defaultNodeSize = {width = 22.0, height = 22.0},
    defaultNodeShape = GraphShape.Circle,
    nodeSize = fn _ => {width = 22.0, height = 22.0},
    nodeShape = fn _ => GraphShape.Circle,
    edgeLength = fn _ => 1.0,
    nodeHeight = fn _ => NONE,
    limits = GraphVizLimits.defaultLimits
  }

  (* ---- Validation helpers ---- *)

  fun checkNonNeg (name : string, x : real) : unit =
    if not (Real.isFinite x) orelse x < 0.0 then
      GraphError.fail (GraphError.InvalidArgument, "GraphTree: invalid " ^ name)
    else ()

  fun checkPos (name : string, x : real) : unit =
    if not (Real.isFinite x) orelse x <= 0.0 then
      GraphError.fail (GraphError.InvalidArgument, "GraphTree: " ^ name ^ " must be positive")
    else ()

  fun validateOptions (opts : options) : unit =
    (GraphVizLimits.validate (#limits opts);
     checkNonNeg ("siblingSepPt", #siblingSepPt opts);
     checkNonNeg ("subtreeSepPt", #subtreeSepPt opts);
     checkNonNeg ("levelSepPt", #levelSepPt opts);
     checkPos ("ringSepPt", #ringSepPt opts);
     checkNonNeg ("componentGapPt", #componentGapPt opts);
     if not (Real.isFinite (#startAngleDeg opts))
        orelse not (Real.isFinite (#sweepDeg opts))
        orelse Real.abs (#sweepDeg opts) <= 1.0e~6
     then GraphError.fail (GraphError.InvalidArgument, "GraphTree: invalid angle specification")
     else ();
     if not (Real.isFinite (#width (#defaultNodeSize opts)))
        orelse #width (#defaultNodeSize opts) <= 0.0
        orelse not (Real.isFinite (#height (#defaultNodeSize opts)))
        orelse #height (#defaultNodeSize opts) <= 0.0
     then GraphError.fail (GraphError.InvalidArgument, "GraphTree: invalid defaultNodeSize")
     else ())

  fun sanitizeNodeSize (opts : options, nid : Graph.node_id) : G.size =
    let
      val s = #nodeSize opts nid
      val w = #width s
      val h = #height s
      val dw = #width (#defaultNodeSize opts)
      val dh = #height (#defaultNodeSize opts)
      val w' = if Real.isFinite w andalso w > 0.0 then w else dw
      val h' = if Real.isFinite h andalso h > 0.0 then h else dh
    in
      {width = w', height = h'}
    end

  fun sanitizeEdgeLen (opts : options, eid : Graph.edge_id) : real =
    let
      val len = #edgeLength opts eid
    in
      if Real.isFinite len andalso len >= 0.0 then len else 1.0
    end

  fun sanitizeNodeHeight (opts : options, nid : Graph.node_id) : real option =
    case #nodeHeight opts nid of
      SOME h => if Real.isFinite h then SOME h else NONE
    | NONE => NONE

  (* ---- Build spanning forest iteratively ---- *)

  fun layoutWithResult (opts : options) (g : ('n, 'e) Graph.t) : result =
    let
      val () = validateOptions opts
      val n = Graph.nodeCount g
      val m = Graph.edgeCount g
      val () = GraphVizLimits.checkNodes (#limits opts, n)
      val () = GraphVizLimits.checkEdges (#limits opts, m)
      val () =
        case #root opts of
          SOME r =>
            if Graph.hasNode (g, r) then ()
            else GraphError.fail (GraphError.InvalidNode, "GraphTree: missing specified root")
        | NONE => ()
    in
      if n = 0 then
        {
          layout = GraphGeom.emptyLayout,
          roots = [],
          treeEdges = [],
          nonTreeEdges = [],
          maxDepth = 0,
          componentCount = 0
        }
      else
        let
          val {csr, nodeToDense, denseToNode} = Graph.toCsrWithMap (fn _ => 1.0) g
          val dir = Graph.direction g
          val edgeList = Graph.edges g
          val edgeVec = Vector.fromList edgeList
          val outPtr = GraphCsr.outPtr csr
          val outDst = GraphCsr.outDst csr
          val outEdge = GraphCsr.outEdge csr

          (* Build flat incoming adjacency for directed/mixed components so weakly
             connected components remain connected under SpanningBfs/SpanningDfs. *)
          val inDeg = Array.array (n, 0)
          val () =
            let
              fun countEdges ei =
                if ei >= m then ()
                else
                  let
                    val (_, dst) = GraphCsr.edgeEndpoints (csr, ei)
                    val isDir = GraphCsr.edgeDirected (csr, ei)
                  in
                    if isDir then Array.update (inDeg, dst, Array.sub (inDeg, dst) + 1) else ();
                    countEdges (ei + 1)
                  end
            in
              countEdges 0
            end

          val inPtr = Array.array (n + 1, 0)
          val () =
            let
              fun prefix (i, acc) =
                if i >= n then Array.update (inPtr, n, acc)
                else
                  (Array.update (inPtr, i, acc);
                   prefix (i + 1, acc + Array.sub (inDeg, i)))
            in
              prefix (0, 0)
            end
          val totalIn = Array.sub (inPtr, n)
          val inSrc = Array.array (totalIn, 0)
          val inEdge = Array.array (totalIn, 0)
          val inCursor = Array.tabulate (n, fn i => Array.sub (inPtr, i))
          val () =
            let
              fun fill ei =
                if ei >= m then ()
                else
                  let
                    val (src, dst) = GraphCsr.edgeEndpoints (csr, ei)
                    val isDir = GraphCsr.edgeDirected (csr, ei)
                  in
                    if isDir then
                      let val pos = Array.sub (inCursor, dst)
                      in
                        Array.update (inSrc, pos, src);
                        Array.update (inEdge, pos, ei);
                        Array.update (inCursor, dst, pos + 1)
                      end
                    else ();
                    fill (ei + 1)
                  end
            in
              fill 0
            end

          (* StrictTree structural check before building spanning forest *)
          val () =
            case #nonTreePolicy opts of
              StrictTree =>
                if GraphCsr.hasSelfLoops csr then
                  GraphError.fail (GraphError.InvalidArgument, "GraphTree: self-loop violates StrictTree")
                else if dir = Graph.Directed then
                  let
                    fun checkIn u =
                      if u >= n then ()
                      else if Array.sub (inDeg, u) > 1 then
                        GraphError.fail (GraphError.InvalidArgument, "GraphTree: node has multiple parents under StrictTree")
                      else checkIn (u + 1)
                  in
                    checkIn 0
                  end
                else ()
            | _ => ()

          val nodeSizes = Vector.tabulate (n, fn u => sanitizeNodeSize (opts, Vector.sub (denseToNode, u)))
          val nodeShapes = Vector.tabulate (n, fn u => #nodeShape opts (Vector.sub (denseToNode, u)))

          val visited = Array.array (n, false)
          val compOf = Array.array (n, ~1)
          val parent = Array.array (n, ~1)
          val parentEdge = Array.array (n, ~1)
          val depth = Array.array (n, 0)
          val firstChild = Array.array (n, ~1)
          val lastChild = Array.array (n, ~1)
          val nextSibling = Array.array (n, ~1)
          val prevSibling = Array.array (n, ~1)
          val childCount = Array.array (n, 0)
          val sibNumber = Array.array (n, 0)
          val isTreeEdge = Array.array (m, false)

          fun appendChild (u, v, eIdx) =
            let
              val fc = Array.sub (firstChild, u)
              val lc = Array.sub (lastChild, u)
              val num = Array.sub (childCount, u)
            in
              Array.update (parent, v, u);
              Array.update (parentEdge, v, eIdx);
              Array.update (depth, v, Array.sub (depth, u) + 1);
              Array.update (sibNumber, v, num);
              Array.update (childCount, u, num + 1);
              if fc = ~1 then
                (Array.update (firstChild, u, v);
                 Array.update (lastChild, u, v))
              else
                (Array.update (nextSibling, lc, v);
                 Array.update (prevSibling, v, lc);
                 Array.update (lastChild, u, v))
            end

          (* Reusable BFS queue / DFS stack buffers *)
          val workBuf = Array.array (n, 0)
          val compNodesArr = Array.array (n, 0)
          val compStarts = DynArray.new (8, 0)
          val compEnds = DynArray.new (8, 0)
          val compRoots = DynArray.new (8, 0)
          val compIdxRef = ref 0
          val zeroInCursor = ref 0
          val anyCursor = ref 0
          val maxDepthRef = ref 0

          fun pickNextRoot () : int option =
            let
              val pref =
                case #root opts of
                  SOME r =>
                    let val rd = nodeToDense r
                    in if not (Array.sub (visited, rd)) then SOME rd else NONE end
                | NONE => NONE
            in
              case pref of
                SOME rd => SOME rd
              | NONE =>
                  let
                    fun findZeroIn i =
                      if i >= n then (zeroInCursor := n; NONE)
                      else if not (Array.sub (visited, i)) andalso Array.sub (inDeg, i) = 0 then
                        (zeroInCursor := i + 1; SOME i)
                      else findZeroIn (i + 1)
                    fun findAny i =
                      if i >= n then (anyCursor := n; NONE)
                      else if not (Array.sub (visited, i)) then
                        (anyCursor := i + 1; SOME i)
                      else findAny (i + 1)
                  in
                    case dir of
                      Graph.Directed =>
                        (case findZeroIn (!zeroInCursor) of
                           SOME u => SOME u
                         | NONE => findAny (!anyCursor))
                    | Graph.Mixed =>
                        (case findZeroIn (!zeroInCursor) of
                           SOME u => SOME u
                         | NONE => findAny (!anyCursor))
                    | Graph.Undirected => findAny (!anyCursor)
                  end
            end

          val totalVisited = ref 0

          fun exploreBfs (rootU : int, cid : int) : int * int =
            let
              val startOff = !totalVisited
              val head = ref 0
              val tail = ref 1
              val () = Array.update (visited, rootU, true)
              val () = Array.update (compOf, rootU, cid)
              val () = Array.update (workBuf, 0, rootU)
              val () = Array.update (compNodesArr, startOff, rootU)
              val countRef = ref 1

              fun visitNbr (u, v, eIdx) =
                if not (Array.sub (visited, v)) then
                  (Array.update (visited, v, true);
                   Array.update (compOf, v, cid);
                   Array.update (isTreeEdge, eIdx, true);
                   appendChild (u, v, eIdx);
                   if Array.sub (depth, v) > !maxDepthRef then maxDepthRef := Array.sub (depth, v) else ();
                   Array.update (workBuf, !tail, v);
                   tail := !tail + 1;
                   Array.update (compNodesArr, startOff + !countRef, v);
                   countRef := !countRef + 1)
                else ()

              fun loop () =
                if !head >= !tail then ()
                else
                  let
                    val u = Array.sub (workBuf, !head)
                    val () = head := !head + 1
                    val s0 = Vector.sub (outPtr, u)
                    val e0 = Vector.sub (outPtr, u + 1)
                    fun scanOut k =
                      if k >= e0 then ()
                      else
                        (visitNbr (u, Vector.sub (outDst, k), Vector.sub (outEdge, k));
                         scanOut (k + 1))
                    val () = scanOut s0
                    val i0 = Array.sub (inPtr, u)
                    val ie = Array.sub (inPtr, u + 1)
                    fun scanIn k =
                      if k >= ie then ()
                      else
                        (visitNbr (u, Array.sub (inSrc, k), Array.sub (inEdge, k));
                         scanIn (k + 1))
                    val () = scanIn i0
                  in
                    loop ()
                  end
              val () = loop ()
              val cnt = !countRef
              val () = totalVisited := startOff + cnt
            in
              (startOff, startOff + cnt)
            end

          fun exploreDfs (rootU : int, cid : int) : int * int =
            let
              val startOff = !totalVisited
              val dfsStk = DynArray.new (32, (0, 0, 0))
              val () = Array.update (visited, rootU, true)
              val () = Array.update (compOf, rootU, cid)
              val () = Array.update (compNodesArr, startOff, rootU)
              val () = DynArray.push (dfsStk, (rootU, Vector.sub (outPtr, rootU), Array.sub (inPtr, rootU)))
              val countRef = ref 1

              fun descend (u, v, eIdx) =
                (Array.update (visited, v, true);
                 Array.update (compOf, v, cid);
                 Array.update (isTreeEdge, eIdx, true);
                 appendChild (u, v, eIdx);
                 if Array.sub (depth, v) > !maxDepthRef then maxDepthRef := Array.sub (depth, v) else ();
                 Array.update (compNodesArr, startOff + !countRef, v);
                 countRef := !countRef + 1;
                 DynArray.push (dfsStk, (v, Vector.sub (outPtr, v), Array.sub (inPtr, v))))

              fun loop () =
                let val sz = DynArray.length dfsStk
                in
                  if sz <= 0 then ()
                  else
                    let
                      val top = sz - 1
                      val (u, ok, ik) = DynArray.sub (dfsStk, top)
                      val oEnd = Vector.sub (outPtr, u + 1)
                      val iEnd = Array.sub (inPtr, u + 1)
                    in
                      if ok < oEnd then
                        let
                          val v = Vector.sub (outDst, ok)
                          val eIdx = Vector.sub (outEdge, ok)
                        in
                          DynArray.update (dfsStk, top, (u, ok + 1, ik));
                          if not (Array.sub (visited, v)) then descend (u, v, eIdx) else ();
                          loop ()
                        end
                      else if ik < iEnd then
                        let
                          val v = Array.sub (inSrc, ik)
                          val eIdx = Array.sub (inEdge, ik)
                        in
                          DynArray.update (dfsStk, top, (u, ok, ik + 1));
                          if not (Array.sub (visited, v)) then descend (u, v, eIdx) else ();
                          loop ()
                        end
                      else
                        (DynArray.pop dfsStk; loop ())
                    end
                end
              val () = loop ()
              val cnt = !countRef
              val () = totalVisited := startOff + cnt
            in
              (startOff, startOff + cnt)
            end

          fun buildForest () =
            case pickNextRoot () of
              NONE => ()
            | SOME r =>
                let
                  val cid = !compIdxRef
                  val () = compIdxRef := cid + 1
                  val (sOff, eOff) =
                    case #nonTreePolicy opts of
                      SpanningDfs => exploreDfs (r, cid)
                    | _ => exploreBfs (r, cid)
                in
                  DynArray.push (compRoots, r);
                  DynArray.push (compStarts, sOff);
                  DynArray.push (compEnds, eOff);
                  buildForest ()
                end
          val () = buildForest ()
          val numComps = !compIdxRef

          (* Under StrictTree, every edge in the graph must be a tree edge. *)
          val () =
            case #nonTreePolicy opts of
              StrictTree =>
                let
                  fun checkAllEdges ei =
                    if ei >= m then ()
                    else if not (Array.sub (isTreeEdge, ei)) then
                      GraphError.fail (GraphError.InvalidArgument,
                        "GraphTree: graph contains cycle or non-tree edge under StrictTree")
                    else checkAllEdges (ei + 1)
                in
                  checkAllEdges 0
                end
            | _ => ()

          (* Iterative preOrder and postOrder over all components *)
          val preOrderArr = Array.array (n, 0)
          val postOrderArr = Array.array (n, 0)
          val stkNode = Array.array (n, 0)
          val stkNext = Array.array (n, ~1)
          val stkPhase = Array.array (n, 0)
          val prePtr = ref 0
          val postPtr = ref 0

          fun computeTraversals () =
            let
              fun doComp c =
                if c >= numComps then ()
                else
                  let
                    val r = DynArray.sub (compRoots, c)
                    val sp = ref 1
                    val () = Array.update (stkNode, 0, r)
                    val () = Array.update (stkNext, 0, Array.sub (firstChild, r))
                    val () = Array.update (stkPhase, 0, 0)
                    fun loop () =
                      if !sp <= 0 then ()
                      else
                        let
                          val top = !sp - 1
                          val u = Array.sub (stkNode, top)
                          val ph = Array.sub (stkPhase, top)
                        in
                          if ph = 0 then
                            (Array.update (preOrderArr, !prePtr, u);
                             prePtr := !prePtr + 1;
                             Array.update (stkPhase, top, 1))
                          else
                            let
                              val ch = Array.sub (stkNext, top)
                            in
                              if ch = ~1 then
                                (Array.update (postOrderArr, !postPtr, u);
                                 postPtr := !postPtr + 1;
                                 sp := top)
                              else
                                (Array.update (stkNext, top, Array.sub (nextSibling, ch));
                                 Array.update (stkNode, !sp, ch);
                                 Array.update (stkNext, !sp, Array.sub (firstChild, ch));
                                 Array.update (stkPhase, !sp, 0);
                                 sp := !sp + 1)
                            end;
                          loop ()
                        end
                  in
                    loop ();
                    doComp (c + 1)
                  end
            in
              doComp 0
            end
          val () = computeTraversals ()

          (* Subtree metrics computed iteratively in postOrder *)
          val subtreeSize = Array.array (n, 1)
          val leafCount = Array.array (n, 0)
          val () =
            let
              fun pass i =
                if i >= n then ()
                else
                  let
                    val u = Array.sub (postOrderArr, i)
                    val fc = Array.sub (firstChild, u)
                  in
                    if fc = ~1 then
                      (Array.update (subtreeSize, u, 1);
                       Array.update (leafCount, u, 1))
                    else
                      let
                        fun sumCh (ch, sz, lf) =
                          if ch = ~1 then (sz, lf)
                          else sumCh (Array.sub (nextSibling, ch),
                                      sz + Array.sub (subtreeSize, ch),
                                      lf + Array.sub (leafCount, ch))
                        val (sz, lf) = sumCh (fc, 1, 0)
                      in
                        Array.update (subtreeSize, u, sz);
                        Array.update (leafCount, u, lf)
                      end;
                    pass (i + 1)
                  end
            in
              pass 0
            end

          (* Final per-node placement results in dense indexing *)
          val posX = Array.array (n, 0.0)
          val posY = Array.array (n, 0.0)
          val placedRadius = Array.array (n, 0.0)
          val hasCactusCircle = Array.array (n, false)

          (* Helper: compute node radius/box center *)
          fun setNodePos (u, x, y) =
            (Array.update (posX, u, x);
             Array.update (posY, u, y))

          (* ---- Mode 1: Iterative Buchheim-Juenger-Leipert O(n) Tidy Tree ---- *)
          fun runTidy () =
            let
              val horizontal =
                case #orientation opts of
                  LeftRight => true
                | RightLeft => true
                | _ => false
              val alongSize = Array.tabulate (n, fn u =>
                let val s = Vector.sub (nodeSizes, u)
                in if horizontal then #height s else #width s end)
              val perpSize = Array.tabulate (n, fn u =>
                let val s = Vector.sub (nodeSizes, u)
                in if horizontal then #width s else #height s end)
              val maxD = !maxDepthRef
              val levelMaxPerp = Array.array (maxD + 1, 0.0)
              val () =
                let
                  fun scan u =
                    if u >= n then ()
                    else
                      let val d = Array.sub (depth, u)
                          val p = Array.sub (perpSize, u)
                      in
                        if p > Array.sub (levelMaxPerp, d) then
                          Array.update (levelMaxPerp, d, p)
                        else ();
                        scan (u + 1)
                      end
                in
                  scan 0
                end
              val levelY = Array.array (maxD + 1, 0.0)
              val lSep = #levelSepPt opts
              val () =
                let
                  fun calc d =
                    if d > maxD then ()
                    else
                      let val prev = Array.sub (levelY, d - 1)
                          val h0 = Array.sub (levelMaxPerp, d - 1)
                          val h1 = Array.sub (levelMaxPerp, d)
                      in
                        Array.update (levelY, d, prev + 0.5 * h0 + lSep + 0.5 * h1);
                        calc (d + 1)
                      end
                in
                  calc 1
                end

              val sibSep = #siblingSepPt opts
              val subSep = if #compact opts then Real.min (#subtreeSepPt opts, #siblingSepPt opts) else #subtreeSepPt opts

              val prelim = Array.array (n, 0.0)
              val modv = Array.array (n, 0.0)
              val shift = Array.array (n, 0.0)
              val change = Array.array (n, 0.0)
              val thread = Array.array (n, ~1)
              val ancestor = Array.tabulate (n, fn i => i)

              fun nextLeft v =
                let val fc = Array.sub (firstChild, v)
                in if fc <> ~1 then fc else Array.sub (thread, v) end
              fun nextRight v =
                let val lc = Array.sub (lastChild, v)
                in if lc <> ~1 then lc else Array.sub (thread, v) end

              fun getAncestor (vim, v, defAnc) =
                let val anc = Array.sub (ancestor, vim)
                in if Array.sub (parent, anc) = Array.sub (parent, v) then anc else defAnc end

              fun moveSubtree (wl, wr, sh) =
                let
                  val subtrees = Real.fromInt (Array.sub (sibNumber, wr) - Array.sub (sibNumber, wl))
                in
                  if subtrees > 0.0 then
                    (Array.update (change, wr, Array.sub (change, wr) - sh / subtrees);
                     Array.update (shift, wr, Array.sub (shift, wr) + sh);
                     Array.update (change, wl, Array.sub (change, wl) + sh / subtrees);
                     Array.update (prelim, wr, Array.sub (prelim, wr) + sh);
                     Array.update (modv, wr, Array.sub (modv, wr) + sh))
                  else ()
                end

              fun executeShifts v =
                let
                  fun loop (w, shAcc, chAcc) =
                    if w = ~1 then ()
                    else
                      let
                        val () = Array.update (prelim, w, Array.sub (prelim, w) + shAcc)
                        val () = Array.update (modv, w, Array.sub (modv, w) + shAcc)
                        val chAcc' = chAcc + Array.sub (change, w)
                        val shAcc' = shAcc + Array.sub (shift, w) + chAcc'
                      in
                        loop (Array.sub (prevSibling, w), shAcc', chAcc')
                      end
                in
                  loop (Array.sub (lastChild, v), 0.0, 0.0)
                end

              fun apportion (v, defAnc) =
                let
                  val w = Array.sub (prevSibling, v)
                in
                  if w = ~1 then defAnc
                  else
                    let
                      val vir = ref v
                      val vor = ref v
                      val vil = ref w
                      val vol = ref (Array.sub (firstChild, Array.sub (parent, v)))
                      val sir = ref (Array.sub (modv, !vir))
                      val sor = ref (Array.sub (modv, !vor))
                      val sil = ref (Array.sub (modv, !vil))
                      val sol = ref (Array.sub (modv, !vol))

                      fun walkLoop () =
                        let
                          val nrl = nextRight (!vil)
                          val nlr = nextLeft (!vir)
                        in
                          if nrl <> ~1 andalso nlr <> ~1 then
                            let
                              val () = vil := nrl
                              val () = vir := nlr
                              val () = vol := nextLeft (!vol)
                              val () = vor := nextRight (!vor)
                              val () = Array.update (ancestor, !vor, v)
                              val reqDist = 0.5 * (Array.sub (alongSize, !vil) + Array.sub (alongSize, !vir)) + subSep
                              val sh = (Array.sub (prelim, !vil) + !sil) - (Array.sub (prelim, !vir) + !sir) + reqDist
                              val () =
                                if sh > 0.0 then
                                  (moveSubtree (getAncestor (!vil, v, defAnc), v, sh);
                                   sir := !sir + sh;
                                   sor := !sor + sh)
                                else ()
                              val () = sil := !sil + Array.sub (modv, !vil)
                              val () = sir := !sir + Array.sub (modv, !vir)
                              val () = sol := !sol + Array.sub (modv, !vol)
                              val () = sor := !sor + Array.sub (modv, !vor)
                            in
                              walkLoop ()
                            end
                          else ()
                        end
                      val () = walkLoop ()
                      val nrl = nextRight (!vil)
                      val nrr = nextRight (!vor)
                      val nlr = nextLeft (!vir)
                      val nll = nextLeft (!vol)
                    in
                      if nrl <> ~1 andalso nrr = ~1 then
                        (Array.update (thread, !vor, nrl);
                         Array.update (modv, !vor, Array.sub (modv, !vor) + !sil - !sor))
                      else ();
                      if nlr <> ~1 andalso nll = ~1 then
                        (Array.update (thread, !vol, nlr);
                         Array.update (modv, !vol, Array.sub (modv, !vol) + !sir - !sol);
                         v)
                      else defAnc
                    end
                end

              (* Iterative Buchheim-Juenger-Leipert firstWalk in postOrder.
                 Each node records its children's midpoint in midVal; its own prelim/modv
                 is set by its parent right after its left sibling is apportioned so
                 apportion shifts propagate accurately across >= 3 siblings. *)
              val midVal = Array.array (n, 0.0)
              val () =
                let
                  fun firstWalkLoop idx =
                    if idx >= n then ()
                    else
                      let
                        val v = Array.sub (postOrderArr, idx)
                        val fc = Array.sub (firstChild, v)
                      in
                        if fc = ~1 then
                          if Array.sub (parent, v) = ~1 then Array.update (prelim, v, 0.0)
                          else ()
                        else
                          let
                            fun walkChildren (w, defAnc) =
                              if w = ~1 then ()
                              else
                                let
                                  val ps = Array.sub (prevSibling, w)
                                  val wHasCh = Array.sub (firstChild, w) <> ~1
                                  val () =
                                    if ps <> ~1 then
                                      let
                                        val sep = 0.5 * (Array.sub (alongSize, ps) + Array.sub (alongSize, w)) + sibSep
                                        val pVal = Array.sub (prelim, ps) + sep
                                      in
                                        Array.update (prelim, w, pVal);
                                        if wHasCh then Array.update (modv, w, pVal - Array.sub (midVal, w))
                                        else ()
                                      end
                                    else if wHasCh then
                                      Array.update (prelim, w, Array.sub (midVal, w))
                                    else
                                      Array.update (prelim, w, 0.0)
                                  val defAnc' = apportion (w, defAnc)
                                in
                                  walkChildren (Array.sub (nextSibling, w), defAnc')
                                end
                            val () = walkChildren (fc, fc)
                            val () = executeShifts v
                            val lc = Array.sub (lastChild, v)
                            val mid = 0.5 * (Array.sub (prelim, fc) + Array.sub (prelim, lc))
                          in
                            Array.update (midVal, v, mid);
                            if Array.sub (parent, v) = ~1 then Array.update (prelim, v, mid)
                            else ()
                          end;
                        firstWalkLoop (idx + 1)
                      end
                in
                  firstWalkLoop 0
                end

              (* Iterative secondWalk in preOrder *)
              val accMod = Array.array (n, 0.0)
              val () =
                let
                  fun secondWalkLoop idx =
                    if idx >= n then ()
                    else
                      let
                        val v = Array.sub (preOrderArr, idx)
                        val p = Array.sub (parent, v)
                        val mVal =
                          if p = ~1 then 0.0
                          else Array.sub (accMod, p) + Array.sub (modv, p)
                        val () = Array.update (accMod, v, mVal)
                        val along = Array.sub (prelim, v) + mVal
                        val perp = Array.sub (levelY, Array.sub (depth, v))
                      in
                        (case #orientation opts of
                           TopDown => setNodePos (v, along, perp)
                         | BottomUp => setNodePos (v, along, ~perp)
                         | LeftRight => setNodePos (v, perp, along)
                         | RightLeft => setNodePos (v, ~perp, along));
                        secondWalkLoop (idx + 1)
                      end
                in
                  secondWalkLoop 0
                end
            in
              ()
            end

          (* ---- Mode 2 & 5: Dendrogram and Rectangular Phylogram ---- *)
          fun runDendroOrPhylo () =
            let
              val horizontal =
                case #orientation opts of
                  LeftRight => true
                | RightLeft => true
                | _ => false
              val alongSize = Array.tabulate (n, fn u =>
                let val s = Vector.sub (nodeSizes, u)
                in if horizontal then #height s else #width s end)
              val perpSize = Array.tabulate (n, fn u =>
                let val s = Vector.sub (nodeSizes, u)
                in if horizontal then #width s else #height s end)
              val sibSep = #siblingSepPt opts
              val lSep = #levelSepPt opts
              val align = case #mode opts of Dendrogram => true | _ => #alignLeaves opts

              (* Assign leaf transverse positions in preOrder *)
              val leafCursor = ref 0.0
              val prevLeafAlong = ref 0.0
              val hasPrevLeaf = ref false
              val alongPos = Array.array (n, 0.0)
              val () =
                let
                  fun assignLeaves idx =
                    if idx >= n then ()
                    else
                      let
                        val u = Array.sub (preOrderArr, idx)
                      in
                        if Array.sub (parent, u) = ~1 then hasPrevLeaf := false else ();
                        if Array.sub (firstChild, u) = ~1 then
                          let
                            val sz = Array.sub (alongSize, u)
                            val x =
                              if not (!hasPrevLeaf) then
                                (hasPrevLeaf := true; 0.0)
                              else
                                !leafCursor + 0.5 * (!prevLeafAlong + sz) + sibSep
                          in
                            leafCursor := x;
                            prevLeafAlong := sz;
                            Array.update (alongPos, u, x)
                          end
                        else ();
                        assignLeaves (idx + 1)
                      end
                in
                  assignLeaves 0
                end

              (* Propagate internal transverse positions bottom-up in postOrder *)
              val bottomHeight = Array.array (n, 0.0)
              val () =
                let
                  fun pass idx =
                    if idx >= n then ()
                    else
                      let
                        val u = Array.sub (postOrderArr, idx)
                        val fc = Array.sub (firstChild, u)
                      in
                        if fc = ~1 then
                          (case sanitizeNodeHeight (opts, Vector.sub (denseToNode, u)) of
                             SOME h => Array.update (bottomHeight, u, h)
                           | NONE => Array.update (bottomHeight, u, 0.0))
                        else
                          let
                            val lc = Array.sub (lastChild, u)
                            val mid = 0.5 * (Array.sub (alongPos, fc) + Array.sub (alongPos, lc))
                            val () = Array.update (alongPos, u, mid)
                            fun maxChildH (c, best) =
                              if c = ~1 then best
                              else
                                let
                                  val pe = Array.sub (parentEdge, c)
                                  val eid = #1 (Vector.sub (edgeVec, pe))
                                  val elen = sanitizeEdgeLen (opts, eid)
                                  val cand = Array.sub (bottomHeight, c) + elen
                                in
                                  maxChildH (Array.sub (nextSibling, c), Real.max (best, cand))
                                end
                            val hVal =
                              case sanitizeNodeHeight (opts, Vector.sub (denseToNode, u)) of
                                SOME h => h
                              | NONE => maxChildH (fc, 0.0)
                          in
                            Array.update (bottomHeight, u, hVal)
                          end;
                        pass (idx + 1)
                      end
                in
                  pass 0
                end

              (* Top-down root-distance computation *)
              val distFromRoot = Array.array (n, 0.0)
              val () =
                let
                  fun pass idx =
                    if idx >= n then ()
                    else
                      let
                        val u = Array.sub (preOrderArr, idx)
                        val p = Array.sub (parent, u)
                      in
                        if p = ~1 then Array.update (distFromRoot, u, 0.0)
                        else
                          let
                            val pe = Array.sub (parentEdge, u)
                            val eid = #1 (Vector.sub (edgeVec, pe))
                            val elen = sanitizeEdgeLen (opts, eid)
                          in
                            Array.update (distFromRoot, u, Array.sub (distFromRoot, p) + elen)
                          end;
                        pass (idx + 1)
                      end
                in
                  pass 0
                end

              (* Compute per-component height scaling so nodes never collide along depth axis *)
              val () =
                let
                  fun doComp c =
                    if c >= numComps then ()
                    else
                      let
                        val r = DynArray.sub (compRoots, c)
                        val sOff = DynArray.sub (compStarts, c)
                        val eOff = DynArray.sub (compEnds, c)
                        val maxSpan =
                          if align then
                            Real.max (1.0e~6, Array.sub (bottomHeight, r))
                          else
                            let
                              fun findMax (k, mx) =
                                if k >= eOff then mx
                                else
                                  let val u = Array.sub (compNodesArr, k)
                                  in findMax (k + 1, Real.max (mx, Array.sub (distFromRoot, u))) end
                            in
                              Real.max (1.0e~6, findMax (sOff, 0.0))
                            end
                        val rootH = Array.sub (bottomHeight, r)
                        val minPerpStep =
                          let
                            fun findMinStep (k, bestScale) =
                              if k >= eOff then bestScale
                              else
                                let
                                  val u = Array.sub (compNodesArr, k)
                                  val p = Array.sub (parent, u)
                                in
                                  if p = ~1 then findMinStep (k + 1, bestScale)
                                  else
                                    let
                                      val dh =
                                        if align then Real.abs (Array.sub (bottomHeight, p) - Array.sub (bottomHeight, u))
                                        else Real.abs (Array.sub (distFromRoot, u) - Array.sub (distFromRoot, p))
                                      val req = 0.5 * (Array.sub (perpSize, p) + Array.sub (perpSize, u)) + lSep
                                      val sc = if dh > 1.0e~9 then req / dh else lSep
                                    in
                                      findMinStep (k + 1, Real.max (bestScale, sc))
                                    end
                                end
                          in
                            findMinStep (sOff, lSep)
                          end
                        val _ = maxSpan
                        fun placeNode k =
                          if k >= eOff then ()
                          else
                            let
                              val u = Array.sub (compNodesArr, k)
                              val along = Array.sub (alongPos, u)
                              val perp =
                                if align then (rootH - Array.sub (bottomHeight, u)) * minPerpStep
                                else Array.sub (distFromRoot, u) * minPerpStep
                            in
                              (case #orientation opts of
                                 TopDown => setNodePos (u, along, perp)
                               | BottomUp => setNodePos (u, along, ~perp)
                               | LeftRight => setNodePos (u, perp, along)
                               | RightLeft => setNodePos (u, ~perp, along));
                              placeNode (k + 1)
                            end
                      in
                        placeNode sOff;
                        doComp (c + 1)
                      end
                in
                  doComp 0
                end
            in
              ()
            end

          (* ---- Mode 3 & 4 & 6: RadialTwopi, RadialTidy, PhylogramCircular ---- *)
          val nodeAngles = Array.array (n, 0.0)
          val nodeRadii = Array.array (n, 0.0)

          fun runRadial (isTidy : bool, isPhylo : bool) =
            let
              val startRad = #startAngleDeg opts * Math.pi / 180.0
              val sweepRad = #sweepDeg opts * Math.pi / 180.0
              val rSep = #ringSepPt opts
              val sibSep = #siblingSepPt opts
              val maxD = !maxDepthRef
              val ringDemand = Array.array (maxD + 1, 0.0)
              val () =
                let
                  fun acc u =
                    if u >= n then ()
                    else
                      let
                        val d = Array.sub (depth, u)
                        val s = Vector.sub (nodeSizes, u)
                        val diam = Math.sqrt (#width s * #width s + #height s * #height s) + sibSep
                      in
                        Array.update (ringDemand, d, Array.sub (ringDemand, d) + diam);
                        acc (u + 1)
                      end
                in
                  acc 0
                end

              val ringRad = Array.array (maxD + 1, 0.0)
              val () =
                let
                  val absSweep = Real.max (0.1, Real.abs sweepRad)
                  fun calc d =
                    if d > maxD then ()
                    else
                      let
                        val baseR = Array.sub (ringRad, d - 1) + rSep
                        val tidyR =
                          if isTidy then Real.max (baseR, Array.sub (ringDemand, d) / absSweep)
                          else baseR
                      in
                        Array.update (ringRad, d, tidyR);
                        calc (d + 1)
                      end
                in
                  calc 1
                end

              val distFromRoot = Array.array (n, 0.0)
              val bottomHeight = Array.array (n, 0.0)
              val () =
                if isPhylo then
                  let
                    fun postPass idx =
                      if idx >= n then ()
                      else
                        let
                          val u = Array.sub (postOrderArr, idx)
                          val fc = Array.sub (firstChild, u)
                        in
                          if fc = ~1 then
                            (case sanitizeNodeHeight (opts, Vector.sub (denseToNode, u)) of
                               SOME h => Array.update (bottomHeight, u, h)
                             | NONE => Array.update (bottomHeight, u, 0.0))
                          else
                            let
                              fun mx (c, best) =
                                if c = ~1 then best
                                else
                                  let
                                    val pe = Array.sub (parentEdge, c)
                                    val eid = #1 (Vector.sub (edgeVec, pe))
                                    val el = sanitizeEdgeLen (opts, eid)
                                  in
                                    mx (Array.sub (nextSibling, c), Real.max (best, Array.sub (bottomHeight, c) + el))
                                  end
                              val hv =
                                case sanitizeNodeHeight (opts, Vector.sub (denseToNode, u)) of
                                  SOME h => h
                                | NONE => mx (fc, 0.0)
                            in
                              Array.update (bottomHeight, u, hv)
                            end;
                          postPass (idx + 1)
                        end
                    fun prePass idx =
                      if idx >= n then ()
                      else
                        let
                          val u = Array.sub (preOrderArr, idx)
                          val p = Array.sub (parent, u)
                        in
                          if p = ~1 then Array.update (distFromRoot, u, 0.0)
                          else
                            let
                              val pe = Array.sub (parentEdge, u)
                              val eid = #1 (Vector.sub (edgeVec, pe))
                            in
                              Array.update (distFromRoot, u, Array.sub (distFromRoot, p) + sanitizeEdgeLen (opts, eid))
                            end;
                          prePass (idx + 1)
                        end
                  in
                    postPass 0;
                    prePass 0
                  end
                else ()

              val wedgeA0 = Array.array (n, 0.0)
              val wedgeA1 = Array.array (n, 0.0)
              val () =
                let
                  fun doComp c =
                    if c >= numComps then ()
                    else
                      let
                        val r = DynArray.sub (compRoots, c)
                      in
                        Array.update (wedgeA0, r, startRad);
                        Array.update (wedgeA1, r, startRad + sweepRad);
                        doComp (c + 1)
                      end
                in
                  doComp 0
                end

              (* Top-down angular wedge distribution *)
              val () =
                let
                  fun pass idx =
                    if idx >= n then ()
                    else
                      let
                        val u = Array.sub (preOrderArr, idx)
                        val a0 = Array.sub (wedgeA0, u)
                        val a1 = Array.sub (wedgeA1, u)
                        val span = a1 - a0
                        val totLeaves = Real.fromInt (Int.max (1, Array.sub (leafCount, u)))
                        fun splitCh (ch, curA) =
                          if ch = ~1 then ()
                          else
                            let
                              val frac = Real.fromInt (Array.sub (leafCount, ch)) / totLeaves
                              val nextA = curA + span * frac
                            in
                              Array.update (wedgeA0, ch, curA);
                              Array.update (wedgeA1, ch, nextA);
                              splitCh (Array.sub (nextSibling, ch), nextA)
                            end
                      in
                        splitCh (Array.sub (firstChild, u), a0);
                        pass (idx + 1)
                      end
                in
                  pass 0
                end

              val () =
                if isPhylo then
                  let
                    (* For circular phylogram, assign evenly spaced angles to leaves then
                       average children angles bottom-up for internal nodes. *)
                    val leafIdx = Array.array (n, 0)
                    val compLeafTotals = Array.array (numComps, 0)
                    val () =
                      let
                        fun countPre idx =
                          if idx >= n then ()
                          else
                            let val u = Array.sub (preOrderArr, idx)
                                val cid = Array.sub (compOf, u)
                            in
                              if Array.sub (firstChild, u) = ~1 then
                                let val k = Array.sub (compLeafTotals, cid)
                                in Array.update (leafIdx, u, k);
                                   Array.update (compLeafTotals, cid, k + 1)
                                end
                              else ();
                              countPre (idx + 1)
                            end
                      in
                        countPre 0
                      end
                    fun passPost idx =
                      if idx >= n then ()
                      else
                        let
                          val u = Array.sub (postOrderArr, idx)
                          val fc = Array.sub (firstChild, u)
                          val cid = Array.sub (compOf, u)
                          val r = DynArray.sub (compRoots, cid)
                          val rad =
                            if #alignLeaves opts then
                              Real.max (0.0, (Array.sub (bottomHeight, r) - Array.sub (bottomHeight, u)) * rSep)
                            else
                              Real.max (0.0, Array.sub (distFromRoot, u) * rSep)
                          val ang =
                            if fc = ~1 then
                              let
                                val tot = Int.max (1, Array.sub (compLeafTotals, cid))
                                val k = Array.sub (leafIdx, u)
                              in
                                startRad + (Real.fromInt k + 0.5) * (sweepRad / Real.fromInt tot)
                              end
                            else
                              let val lc = Array.sub (lastChild, u)
                              in 0.5 * (Array.sub (nodeAngles, fc) + Array.sub (nodeAngles, lc)) end
                        in
                          Array.update (nodeAngles, u, ang);
                          Array.update (nodeRadii, u, rad);
                          setNodePos (u, rad * Math.cos ang, rad * Math.sin ang);
                          passPost (idx + 1)
                        end
                  in
                    passPost 0
                  end
                else
                  let
                    fun passPre idx =
                      if idx >= n then ()
                      else
                        let
                          val u = Array.sub (preOrderArr, idx)
                          val d = Array.sub (depth, u)
                          val rad = Array.sub (ringRad, d)
                          val ang = 0.5 * (Array.sub (wedgeA0, u) + Array.sub (wedgeA1, u))
                        in
                          Array.update (nodeAngles, u, ang);
                          Array.update (nodeRadii, u, rad);
                          if d = 0 then setNodePos (u, 0.0, 0.0)
                          else setNodePos (u, rad * Math.cos ang, rad * Math.sin ang);
                          passPre (idx + 1)
                        end
                  in
                    passPre 0
                  end
            in
              ()
            end

          (* ---- Mode 7: Balloon Tree ---- *)
          fun runBalloon () =
            let
              val sibSep = #siblingSepPt opts
              val lSep = #levelSepPt opts
              val startRad = #startAngleDeg opts * Math.pi / 180.0
              val ownR = Array.tabulate (n, fn u =>
                let val s = Vector.sub (nodeSizes, u)
                in 0.5 * Math.sqrt (#width s * #width s + #height s * #height s) end)
              val diskR = Array.array (n, 0.0)
              val orbitR = Array.array (n, 0.0)

              fun asinClamped x =
                let val c = Real.max (~1.0, Real.min (1.0, x))
                in Math.asin c end

              fun sumAngles (fc, rOrbit, pad) =
                let
                  fun go (c, acc) =
                    if c = ~1 then acc
                    else
                      let val rc = Array.sub (diskR, c) + pad
                          val s = Real.min (1.0, rc / Real.max (1.0e~6, rOrbit))
                      in go (Array.sub (nextSibling, c), acc + 2.0 * asinClamped s) end
                in
                  go (fc, 0.0)
                end

              (* Bottom-up enclosing disk computation *)
              val () =
                let
                  fun pass idx =
                    if idx >= n then ()
                    else
                      let
                        val u = Array.sub (postOrderArr, idx)
                        val fc = Array.sub (firstChild, u)
                      in
                        if fc = ~1 then
                          Array.update (diskR, u, Array.sub (ownR, u))
                        else
                          let
                            val k = Array.sub (childCount, u)
                            fun scanCh (c, mx, sm) =
                              if c = ~1 then (mx, sm)
                              else
                                let val rc = Array.sub (diskR, c)
                                in scanCh (Array.sub (nextSibling, c), Real.max (mx, rc), sm + rc) end
                            val (maxChildR, sumChildR) = scanCh (fc, 0.0, 0.0)
                            val pad = 0.5 * sibSep
                            val minOrbit = Array.sub (ownR, u) + maxChildR + lSep * 0.5 + pad
                            val rOpt =
                              if k = 1 then minOrbit
                              else
                                let
                                  val hiInit = Real.max (minOrbit + 1.0, minOrbit + sumChildR + Real.fromInt k * pad)
                                  fun bsearch (lo, hi, it) =
                                    if it >= 32 then hi
                                    else
                                      let val mid = 0.5 * (lo + hi)
                                          val angSum = sumAngles (fc, mid, pad)
                                      in
                                        if angSum <= 2.0 * Math.pi then bsearch (lo, mid, it + 1)
                                        else bsearch (mid, hi, it + 1)
                                      end
                                in
                                  bsearch (minOrbit, hiInit, 0)
                                end
                          in
                            Array.update (orbitR, u, rOpt);
                            Array.update (diskR, u, rOpt + maxChildR)
                          end;
                        pass (idx + 1)
                      end
                in
                  pass 0
                end

              (* Top-down orbit placement *)
              val baseAngle = Array.array (n, startRad)
              val () =
                let
                  fun pass idx =
                    if idx >= n then ()
                    else
                      let
                        val u = Array.sub (preOrderArr, idx)
                        val p = Array.sub (parent, u)
                        val ux = Array.sub (posX, u)
                        val uy = Array.sub (posY, u)
                        val fc = Array.sub (firstChild, u)
                      in
                        if p = ~1 then setNodePos (u, 0.0, 0.0) else ();
                        if fc <> ~1 then
                          let
                            val rOrb = Array.sub (orbitR, u)
                            val pad = 0.5 * sibSep
                            val totA = Real.max (1.0e~6, sumAngles (fc, rOrb, pad))
                            val scaleA = (2.0 * Math.pi) / totA
                            val aStart = Array.sub (baseAngle, u)
                            fun placeCh (c, curA) =
                              if c = ~1 then ()
                              else
                                let
                                  val rc = Array.sub (diskR, c) + pad
                                  val w = 2.0 * asinClamped (Real.min (1.0, rc / Real.max (1.0e~6, rOrb))) * scaleA
                                  val theta = curA + 0.5 * w
                                  val cx = ux + rOrb * Math.cos theta
                                  val cy = uy + rOrb * Math.sin theta
                                in
                                  setNodePos (c, cx, cy);
                                  Array.update (baseAngle, c, theta - Math.pi);
                                  placeCh (Array.sub (nextSibling, c), curA + w)
                                end
                          in
                            placeCh (fc, aStart)
                          end
                        else ();
                        pass (idx + 1)
                      end
                in
                  pass 0
                end
            in
              ()
            end

          (* ---- Mode 8: Cactus Group Tree ---- *)
          fun runCactus () =
            let
              val startRad = #startAngleDeg opts * Math.pi / 180.0
              val sweepRad = #sweepDeg opts * Math.pi / 180.0
              val sibSep = #siblingSepPt opts
              val ownR = Array.tabulate (n, fn u =>
                let val s = Vector.sub (nodeSizes, u)
                in 0.5 * Real.max (#width s, #height s) end)
              (* Scale circle radius smoothly with subtreeSize while respecting nodeSize *)
              val cactusR = Array.tabulate (n, fn u =>
                let val sz = Real.fromInt (Array.sub (subtreeSize, u))
                in Array.sub (ownR, u) * (1.0 + 0.35 * Math.sqrt (Real.max (0.0, sz - 1.0))) end)
              val wedgeA0 = Array.array (n, 0.0)
              val wedgeA1 = Array.array (n, 0.0)
              val nodeDir = Array.array (n, startRad)
              val () =
                let
                  fun doComp c =
                    if c >= numComps then ()
                    else
                      let val r = DynArray.sub (compRoots, c)
                      in
                        Array.update (wedgeA0, r, startRad);
                        Array.update (wedgeA1, r, startRad + sweepRad);
                        setNodePos (r, 0.0, 0.0);
                        Array.update (placedRadius, r, Array.sub (cactusR, r));
                        Array.update (hasCactusCircle, r, true);
                        doComp (c + 1)
                      end
                in
                  doComp 0
                end

              (* Top-down tangent cone placement: children sit externally tangent to parent
                 circle within disjoint angular sub-cones so no two subtrees ever intersect. *)
              val () =
                let
                  fun pass idx =
                    if idx >= n then ()
                    else
                      let
                        val u = Array.sub (preOrderArr, idx)
                        val ux = Array.sub (posX, u)
                        val uy = Array.sub (posY, u)
                        val ru = Array.sub (placedRadius, u)
                        val fc = Array.sub (firstChild, u)
                        val p = Array.sub (parent, u)
                        val (a0, a1) =
                          if p = ~1 then (Array.sub (wedgeA0, u), Array.sub (wedgeA1, u))
                          else
                            let
                              val dirAng = Array.sub (nodeDir, u)
                              val half = 0.38 * Real.abs (Array.sub (wedgeA1, u) - Array.sub (wedgeA0, u))
                              val halfClamped = Real.min (0.42 * Math.pi, Real.max (0.22, half))
                            in
                              (dirAng - halfClamped, dirAng + halfClamped)
                            end
                        val span = a1 - a0
                        val totSub = Real.fromInt (Int.max (1, Array.sub (subtreeSize, u) - 1))
                        val pad = Real.max (2.0, 0.5 * sibSep)
                        fun placeCh (c, curA) =
                          if c = ~1 then ()
                          else
                            let
                              val wFrac = Real.fromInt (Array.sub (subtreeSize, c)) / totSub
                              val cw = span * wFrac
                              val halfW = 0.5 * Real.abs cw
                              val theta = curA + 0.5 * cw
                              val rawRc = Array.sub (cactusR, c)
                              val maxConeR =
                                if halfW < 0.48 * Math.pi then
                                  let val sinH = Math.sin halfW
                                      val denom = Real.max (0.05, 1.0 - sinH)
                                  in (ru * sinH) / denom end
                                else rawRc
                              val rc = Real.max (Array.sub (ownR, c), Real.min (rawRc, Real.max (Array.sub (ownR, c), maxConeR)))
                              val minSibDist =
                                if Array.sub (childCount, u) >= 2 andalso halfW < 0.48 * Math.pi then
                                  (rc + 0.5 * pad) / Real.max (0.08, Math.sin halfW)
                                else 0.0
                              val dist = Real.max (ru + rc + pad, minSibDist)
                              val cx = ux + dist * Math.cos theta
                              val cy = uy + dist * Math.sin theta
                            in
                              setNodePos (c, cx, cy);
                              Array.update (placedRadius, c, rc);
                              Array.update (hasCactusCircle, c, true);
                              Array.update (nodeDir, c, theta);
                              Array.update (wedgeA0, c, curA);
                              Array.update (wedgeA1, c, curA + cw);
                              placeCh (Array.sub (nextSibling, c), curA + cw)
                            end
                      in
                        if fc <> ~1 then placeCh (fc, a0) else ();
                        pass (idx + 1)
                      end
                in
                  pass 0
                end
            in
              ()
            end

          (* Run the selected mode *)
          val () =
            case #mode opts of
              TidyReingoldTilford => runTidy ()
            | Dendrogram => runDendroOrPhylo ()
            | PhylogramRectangular => runDendroOrPhylo ()
            | RadialTwopi => runRadial (false, false)
            | RadialTidy => runRadial (true, false)
            | PhylogramCircular => runRadial (false, true)
            | Balloon => runBalloon ()
            | CactusGroup => runCactus ()

          (* Pack disconnected components side-by-side horizontally *)
          val () =
            if numComps > 1 then
              let
                val gap = #componentGapPt opts
                fun packComp (c, nextMinX) =
                  if c >= numComps then ()
                  else
                    let
                      val sOff = DynArray.sub (compStarts, c)
                      val eOff = DynArray.sub (compEnds, c)
                      fun compBounds (k, minX, minY, maxX, maxY) =
                        if k >= eOff then (minX, minY, maxX, maxY)
                        else
                          let
                            val u = Array.sub (compNodesArr, k)
                            val cx = Array.sub (posX, u)
                            val cy = Array.sub (posY, u)
                            val sz = Vector.sub (nodeSizes, u)
                            val hw = if Array.sub (hasCactusCircle, u) then Array.sub (placedRadius, u) else 0.5 * #width sz
                            val hh = if Array.sub (hasCactusCircle, u) then Array.sub (placedRadius, u) else 0.5 * #height sz
                          in
                            compBounds (k + 1,
                              Real.min (minX, cx - hw),
                              Real.min (minY, cy - hh),
                              Real.max (maxX, cx + hw),
                              Real.max (maxY, cy + hh))
                          end
                      val (bMinX, bMinY, bMaxX, _) =
                        compBounds (sOff, Real.posInf, Real.posInf, Real.negInf, Real.negInf)
                      val dx = nextMinX - bMinX
                      val dy = ~bMinY
                      fun shiftComp k =
                        if k >= eOff then ()
                        else
                          let val u = Array.sub (compNodesArr, k)
                          in
                            Array.update (posX, u, Array.sub (posX, u) + dx);
                            Array.update (posY, u, Array.sub (posY, u) + dy);
                            shiftComp (k + 1)
                          end
                      val () = shiftComp sOff
                      val w = bMaxX - bMinX
                    in
                      packComp (c + 1, nextMinX + w + gap)
                    end
              in
                packComp (0, 0.0)
              end
            else ()

          (* Shift entire layout so minX = 0, minY = 0 *)
          val (gMinX, gMinY) =
            let
              fun scan (u, mnX, mnY) =
                if u >= n then (mnX, mnY)
                else
                  let
                    val cx = Array.sub (posX, u)
                    val cy = Array.sub (posY, u)
                    val sz = Vector.sub (nodeSizes, u)
                    val hw = if Array.sub (hasCactusCircle, u) then Array.sub (placedRadius, u) else 0.5 * #width sz
                    val hh = if Array.sub (hasCactusCircle, u) then Array.sub (placedRadius, u) else 0.5 * #height sz
                  in
                    scan (u + 1, Real.min (mnX, cx - hw), Real.min (mnY, cy - hh))
                  end
            in
              scan (0, Real.posInf, Real.posInf)
            end
          val () =
            let
              fun shift u =
                if u >= n then ()
                else
                  (Array.update (posX, u, Array.sub (posX, u) - gMinX);
                   Array.update (posY, u, Array.sub (posY, u) - gMinY);
                   shift (u + 1))
            in
              shift 0
            end

          (* Build GraphGeom.node_geom vector *)
          val nodeGeoms = Vector.tabulate (n, fn u =>
            let
              val nid = Vector.sub (denseToNode, u)
              val cx = Array.sub (posX, u)
              val cy = Array.sub (posY, u)
              val sz = Vector.sub (nodeSizes, u)
              val (hw, hh) =
                if Array.sub (hasCactusCircle, u) then
                  let val r = Array.sub (placedRadius, u) in (r, r) end
                else (0.5 * #width sz, 0.5 * #height sz)
              val box = {minX = cx - hw, minY = cy - hh, maxX = cx + hw, maxY = cy + hh}
              val shp =
                if Array.sub (hasCactusCircle, u) then GraphShape.Circle
                else Vector.sub (nodeShapes, u)
            in
              {node = nid, box = box, center = G.pt (cx, cy), shape = shp}
            end)

          (* Route edges cleanly according to edgeRouting and tree_mode *)
          fun routeOneEdge ei : GraphGeom.edge_geom =
            let
              val (eid, {src, dst, ...}) = Vector.sub (edgeVec, ei)
              val su = nodeToDense src
              val dv = nodeToDense dst
              val sng = Vector.sub (nodeGeoms, su)
              val dng = Vector.sub (nodeGeoms, dv)
              val sc = #center sng
              val dc = #center dng
              val (pStart, pEnd) =
                if su = dv then (sc, dc)
                else GraphShape.clipEdge {
                  srcShape = #shape sng, srcBox = #box sng,
                  dstShape = #shape dng, dstBox = #box dng
                }
            in
              if su = dv then
                let
                  val b = #box sng
                  val rx = 0.5 * (#maxX b - #minX b)
                  val ry = 0.5 * (#maxY b - #minY b)
                  val p0 = G.pt (#x sc + rx, #y sc - 0.3 * ry)
                  val c1 = G.pt (#x sc + rx + 20.0, #y sc - ry - 18.0)
                  val c2 = G.pt (#x sc + rx + 20.0, #y sc + ry + 18.0)
                  val p1 = G.pt (#x sc + rx, #y sc + 0.3 * ry)
                in
                  {
                    edge = eid,
                    segments = [G.SegCubic (p0, c1, c2, p1)],
                    bendPoints = [c1, c2],
                    junctionPoints = [],
                    srcPort = NONE,
                    dstPort = NONE
                  }
                end
              else if not (Array.sub (isTreeEdge, ei)) then
                {
                  edge = eid,
                  segments = [G.SegLine (pStart, pEnd)],
                  bendPoints = [],
                  junctionPoints = [],
                  srcPort = NONE,
                  dstPort = NONE
                }
              else
                case #edgeRouting opts of
                  RouteStraight =>
                    {
                      edge = eid,
                      segments = [G.SegLine (pStart, pEnd)],
                      bendPoints = [],
                      junctionPoints = [],
                      srcPort = NONE,
                      dstPort = NONE
                    }
                | RouteOrthogonalElbow =>
                    let
                      val (pNode, cNode) =
                        if Array.sub (parent, dv) = su then (sng, dng)
                        else (dng, sng)
                      val pc = #center pNode
                      val cc = #center cNode
                      val horizontal =
                        case #orientation opts of
                          LeftRight => true
                        | RightLeft => true
                        | _ => false
                      val elbow =
                        if horizontal then G.pt (#x pc, #y cc)
                        else G.pt (#x cc, #y pc)
                      val sClip = GraphShape.clipSegmentToShape {
                        shape = #shape pNode, box = #box pNode,
                        insidePt = pc, outsidePt = elbow
                      }
                      val cClip = GraphShape.clipSegmentToShape {
                        shape = #shape cNode, box = #box cNode,
                        insidePt = cc, outsidePt = elbow
                      }
                      val segs =
                        if Array.sub (parent, dv) = su then
                          [G.SegLine (sClip, elbow), G.SegLine (elbow, cClip)]
                        else
                          [G.SegLine (cClip, elbow), G.SegLine (elbow, sClip)]
                    in
                      {
                        edge = eid,
                        segments = segs,
                        bendPoints = [elbow],
                        junctionPoints = [],
                        srcPort = NONE,
                        dstPort = NONE
                      }
                    end
                | RouteCurved =>
                    let
                      val horizontal =
                        case #orientation opts of
                          LeftRight => true
                        | RightLeft => true
                        | _ => false
                      val (c1, c2) =
                        if horizontal then
                          let val xm = 0.5 * (#x pStart + #x pEnd)
                          in (G.pt (xm, #y pStart), G.pt (xm, #y pEnd)) end
                        else
                          let val ym = 0.5 * (#y pStart + #y pEnd)
                          in (G.pt (#x pStart, ym), G.pt (#x pEnd, ym)) end
                    in
                      {
                        edge = eid,
                        segments = [G.SegCubic (pStart, c1, c2, pEnd)],
                        bendPoints = [c1, c2],
                        junctionPoints = [],
                        srcPort = NONE,
                        dstPort = NONE
                      }
                    end
                | RouteRadialArc =>
                    let
                      val isParentToChild = (Array.sub (parent, dv) = su)
                      val (pU, cV) = if isParentToChild then (su, dv) else (dv, su)
                      val ru = Array.sub (nodeRadii, pU)
                      val au = Array.sub (nodeAngles, pU)
                      val av = Array.sub (nodeAngles, cV)
                    in
                      if #mode opts = PhylogramCircular andalso ru > 1.0e~6 andalso Real.abs (av - au) > 1.0e~6 then
                        let
                          val pc = #center (Vector.sub (nodeGeoms, pU))
                          val cc = #center (Vector.sub (nodeGeoms, cV))
                          val pRad = G.pt (#x pc + ru * (Math.cos av - Math.cos au),
                                           #y pc + ru * (Math.sin av - Math.sin au))
                        in
                          if G.dist (pc, pRad) <= 1.0e~6 then
                            {
                              edge = eid,
                              segments = [G.SegLine (pStart, pEnd)],
                              bendPoints = [],
                              junctionPoints = [],
                              srcPort = NONE,
                              dstPort = NONE
                            }
                          else
                            let
                              val diff = av - au
                              val sweep = diff >= 0.0
                              val large = Real.abs diff > Math.pi
                              val segs =
                                if isParentToChild then
                                  [G.SegArc {
                                     from = pc, rx = ru, ry = ru,
                                     xAxisRotationDeg = 0.0,
                                     largeArc = large, sweep = sweep, to = pRad
                                   },
                                   G.SegLine (pRad, cc)]
                                else
                                  [G.SegLine (cc, pRad),
                                   G.SegArc {
                                     from = pRad, rx = ru, ry = ru,
                                     xAxisRotationDeg = 0.0,
                                     largeArc = large, sweep = not sweep, to = pc
                                   }]
                            in
                              {
                                edge = eid,
                                segments = segs,
                                bendPoints = [pRad],
                                junctionPoints = [],
                                srcPort = NONE,
                                dstPort = NONE
                              }
                            end
                        end
                      else
                        {
                          edge = eid,
                          segments = [G.SegLine (pStart, pEnd)],
                          bendPoints = [],
                          junctionPoints = [],
                          srcPort = NONE,
                          dstPort = NONE
                        }
                    end
            end

          val edgeGeoms = Vector.tabulate (m, routeOneEdge)

          val lay = GraphGeom.makeLayout {
            nodes = nodeGeoms,
            ports = Vector.fromList [],
            clusters = Vector.fromList [],
            edges = edgeGeoms,
            labels = Vector.fromList []
          }

          val rootsList =
            let
              fun build (i, acc) =
                if i < 0 then acc
                else build (i - 1, Vector.sub (denseToNode, DynArray.sub (compRoots, i)) :: acc)
            in
              build (numComps - 1, [])
            end

          val (treeE, nonTreeE) =
            let
              fun split (ei, te, nte) =
                if ei < 0 then (te, nte)
                else
                  let val eid = #1 (Vector.sub (edgeVec, ei))
                  in
                    if Array.sub (isTreeEdge, ei) then split (ei - 1, eid :: te, nte)
                    else split (ei - 1, te, eid :: nte)
                  end
            in
              split (m - 1, [], [])
            end
        in
          {
            layout = lay,
            roots = rootsList,
            treeEdges = treeE,
            nonTreeEdges = nonTreeE,
            maxDepth = !maxDepthRef,
            componentCount = numComps
          }
        end
    end

  fun layout opts g = #layout (layoutWithResult opts g)

  fun hierarchyToGraph (h : GraphHierarchy.t) : (int, real) Graph.t =
    let
      val cCount = GraphHierarchy.clusterCount h
      val nCount = GraphHierarchy.nodeCount h
      val dir = Graph.Directed
      val g0 = Graph.empty dir
      fun addClusterNodes (c, acc) =
        if c >= cCount then acc
        else addClusterNodes (c + 1, #1 (Graph.addNode (acc, c)))
      val g1 = addClusterNodes (0, g0)
      (* Leaf clusters in GraphHierarchy represent clusters, while leaf vertices 0..nCount-1
         may live inside clusters; if fromDendrogram was used, clusterCount = 2*n - 1 or
         flat/tree hierarchy assigns directNodes to clusters. Attach directNodes as child nodes
         only when they are distinct from cluster ids (i.e. when cCount = 1 or multi-node clusters). *)
      fun addClusterEdges (c, acc) =
        if c >= cCount then acc
        else
          let
            val chs = GraphHierarchy.children (h, c)
            fun addCh (ch :: rest, gAcc) =
                  let
                    val w = Real.abs (GraphHierarchy.clusterHeight (h, c) - GraphHierarchy.clusterHeight (h, ch))
                    val w' = if w > 1.0e~9 then w else 1.0
                  in
                    addCh (rest, #1 (Graph.addEdge (gAcc, {src = c, dst = ch, data = w'})))
                  end
              | addCh ([], gAcc) = gAcc
          in
            addClusterEdges (c + 1, addCh (chs, acc))
          end
      val g2 = addClusterEdges (0, g1)
      (* If clusters have no cluster children and nCount > 0 (e.g. GraphHierarchy.flat), attach
         directNodes as leaf vertices offset by cCount so every leaf appears in the tree. *)
      val hasClusterEdges = Graph.edgeCount g2 > 0
      val g3 =
        if hasClusterEdges orelse nCount = 0 then g2
        else
          let
            fun addLeaves (u, acc) =
              if u >= nCount then acc
              else
                let
                  val p = GraphHierarchy.nodeCluster (h, u)
                  val (acc1, uid) = Graph.addNode (acc, u)
                  val (acc2, _) = Graph.addEdge (acc1, {src = p, dst = uid, data = 1.0})
                in
                  addLeaves (u + 1, acc2)
                end
          in
            addLeaves (0, g2)
          end
    in
      g3
    end

  fun layoutHierarchyWithResult (opts : options) (h : GraphHierarchy.t) : result =
    let
      val () = GraphVizLimits.validate (#limits opts)
      val cCount = GraphHierarchy.clusterCount h
      val nCount = GraphHierarchy.nodeCount h
    in
      if cCount = 0 then
        {
          layout = GraphGeom.emptyLayout,
          roots = [],
          treeEdges = [],
          nonTreeEdges = [],
          maxDepth = 0,
          componentCount = 0
        }
      else
        let
          val () = GraphVizLimits.checkNodes (#limits opts, cCount)
          val maxE = #maxEdges (#limits opts)
          fun countClusterEdges (c, acc) =
            if c >= cCount then acc
            else
              let val k = List.length (GraphHierarchy.children (h, c))
              in
                if k > maxE - acc then
                  (GraphVizLimits.checkEdges (#limits opts, maxE + 1); acc)
                else countClusterEdges (c + 1, acc + k)
              end
          val clusEdges = countClusterEdges (0, 0)
          val finalNodes = if clusEdges > 0 orelse nCount = 0 then cCount else cCount + nCount
          val finalEdges = if clusEdges > 0 orelse nCount = 0 then clusEdges else nCount
          val () = GraphVizLimits.checkNodes (#limits opts, finalNodes)
          val () = GraphVizLimits.checkEdges (#limits opts, finalEdges)
          val g = hierarchyToGraph h
          val r = GraphHierarchy.root h
          val opts' : options = {
            mode = #mode opts,
            orientation = #orientation opts,
            edgeRouting = #edgeRouting opts,
            nonTreePolicy = #nonTreePolicy opts,
            root = SOME r,
            compact = #compact opts,
            alignLeaves = #alignLeaves opts,
            siblingSepPt = #siblingSepPt opts,
            subtreeSepPt = #subtreeSepPt opts,
            levelSepPt = #levelSepPt opts,
            ringSepPt = #ringSepPt opts,
            componentGapPt = #componentGapPt opts,
            startAngleDeg = #startAngleDeg opts,
            sweepDeg = #sweepDeg opts,
            defaultNodeSize = #defaultNodeSize opts,
            defaultNodeShape = #defaultNodeShape opts,
            nodeSize = #nodeSize opts,
            nodeShape = #nodeShape opts,
            edgeLength = fn eid =>
              (case Graph.findEdge (g, eid) of
                 SOME info => #data info
               | NONE => 1.0),
            nodeHeight = fn nid =>
              if nid < cCount then SOME (GraphHierarchy.clusterHeight (h, nid))
              else NONE,
            limits = #limits opts
          }
        in
          layoutWithResult opts' g
        end
    end

  fun layoutHierarchy opts h = #layout (layoutHierarchyWithResult opts h)
end
