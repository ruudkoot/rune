(* Statistical relational graph layouts (ggraph): arc/linear diagrams, weighted
   chord diagrams with ribbon Bezier arcs, hive plots, seriated adjacency
   matrices, and focus/ego/centrality concentric rings.

   Implements: GRAPH_RELATIONAL *)
structure GraphRelational :> GRAPH_RELATIONAL =
struct
  structure G = Geom2d

  datatype relational_mode =
      ArcLinear
    | ChordDiagram
    | HivePlot
    | AdjMatrix
    | FocusConcentric

  datatype node_order =
      OrderInput
    | OrderDegree
    | OrderCommunity
    | OrderRcm
    | OrderSpectral
    | OrderCustom of Graph.node_id -> real

  datatype linear_axis =
      LinearHorizontal
    | LinearVertical

  datatype arc_side =
      ArcAbove
    | ArcBelow
    | ArcAlternate
    | ArcByDirection

  datatype hive_partition =
      HiveByDegreeRole
    | HiveByCommunity
    | HiveCustom of Graph.node_id -> int

  datatype focus_mode =
      FocusEgo of Graph.node_id
    | FocusPageRank
    | FocusDegree
    | FocusBetweenness

  type chord_sector = {
    node : Graph.node_id,
    center : G.point,
    innerRadius : real,
    outerRadius : real,
    startAngleRad : real,
    endAngleRad : real,
    totalWeight : real
  }

  type chord_ribbon = {
    edge : Graph.edge_id,
    src : Graph.node_id,
    dst : Graph.node_id,
    weight : real,
    contours : G.segment list list
  }

  type matrix_cell = {
    rowNode : Graph.node_id,
    colNode : Graph.node_id,
    edge : Graph.edge_id,
    weight : real,
    box : G.box
  }

  type options = {
    mode : relational_mode,
    nodeOrder : node_order,
    linearAxis : linear_axis,
    arcSide : arc_side,
    hivePartition : hive_partition,
    focusMode : focus_mode,
    edgeWeight : Graph.edge_id -> real,
    nodeMetric : (Graph.node_id -> real) option,
    nodeSepPt : real,
    ringSepPt : real,
    innerRadiusPt : real,
    outerRadiusPt : real,
    chordRadiusPt : real,
    chordThicknessPt : real,
    chordGapDeg : real,
    proportionalSectors : bool,
    arcHeightRatio : real,
    cellSizePt : real,
    axisAnglesDeg : real list,
    focusRings : int,
    defaultNodeSize : G.size,
    nodeSize : Graph.node_id -> G.size,
    limits : GraphVizLimits.limits
  }

  type result = {
    layout : GraphGeom.layout,
    order : Graph.node_id list,
    chordSectors : chord_sector list,
    chordRibbons : chord_ribbon list,
    matrixCells : matrix_cell list,
    ringAssignments : (Graph.node_id * int) list
  }

  val defaultArcOptions : options = {
    mode = ArcLinear,
    nodeOrder = OrderCommunity,
    linearAxis = LinearHorizontal,
    arcSide = ArcByDirection,
    hivePartition = HiveByDegreeRole,
    focusMode = FocusPageRank,
    edgeWeight = fn _ => 1.0,
    nodeMetric = NONE,
    nodeSepPt = 16.0,
    ringSepPt = 44.0,
    innerRadiusPt = 36.0,
    outerRadiusPt = 160.0,
    chordRadiusPt = 110.0,
    chordThicknessPt = 14.0,
    chordGapDeg = 3.0,
    proportionalSectors = true,
    arcHeightRatio = 0.5,
    cellSizePt = 22.0,
    axisAnglesDeg = [~90.0, 30.0, 150.0],
    focusRings = 3,
    defaultNodeSize = {width = 20.0, height = 20.0},
    nodeSize = fn _ => {width = 20.0, height = 20.0},
    limits = GraphVizLimits.defaultLimits
  }

  val defaultChordOptions : options = {
    mode = ChordDiagram,
    nodeOrder = OrderDegree,
    linearAxis = LinearHorizontal,
    arcSide = ArcByDirection,
    hivePartition = HiveByDegreeRole,
    focusMode = FocusPageRank,
    edgeWeight = fn _ => 1.0,
    nodeMetric = NONE,
    nodeSepPt = 14.0,
    ringSepPt = 44.0,
    innerRadiusPt = 36.0,
    outerRadiusPt = 160.0,
    chordRadiusPt = 110.0,
    chordThicknessPt = 16.0,
    chordGapDeg = 3.0,
    proportionalSectors = true,
    arcHeightRatio = 0.5,
    cellSizePt = 22.0,
    axisAnglesDeg = [~90.0, 30.0, 150.0],
    focusRings = 3,
    defaultNodeSize = {width = 20.0, height = 20.0},
    nodeSize = fn _ => {width = 20.0, height = 20.0},
    limits = GraphVizLimits.defaultLimits
  }

  val defaultHiveOptions : options = {
    mode = HivePlot,
    nodeOrder = OrderDegree,
    linearAxis = LinearHorizontal,
    arcSide = ArcByDirection,
    hivePartition = HiveByDegreeRole,
    focusMode = FocusPageRank,
    edgeWeight = fn _ => 1.0,
    nodeMetric = NONE,
    nodeSepPt = 14.0,
    ringSepPt = 44.0,
    innerRadiusPt = 36.0,
    outerRadiusPt = 160.0,
    chordRadiusPt = 110.0,
    chordThicknessPt = 14.0,
    chordGapDeg = 3.0,
    proportionalSectors = true,
    arcHeightRatio = 0.5,
    cellSizePt = 22.0,
    axisAnglesDeg = [~90.0, 30.0, 150.0],
    focusRings = 3,
    defaultNodeSize = {width = 18.0, height = 18.0},
    nodeSize = fn _ => {width = 18.0, height = 18.0},
    limits = GraphVizLimits.defaultLimits
  }

  val defaultMatrixOptions : options = {
    mode = AdjMatrix,
    nodeOrder = OrderRcm,
    linearAxis = LinearHorizontal,
    arcSide = ArcByDirection,
    hivePartition = HiveByDegreeRole,
    focusMode = FocusPageRank,
    edgeWeight = fn _ => 1.0,
    nodeMetric = NONE,
    nodeSepPt = 12.0,
    ringSepPt = 44.0,
    innerRadiusPt = 36.0,
    outerRadiusPt = 160.0,
    chordRadiusPt = 110.0,
    chordThicknessPt = 14.0,
    chordGapDeg = 3.0,
    proportionalSectors = true,
    arcHeightRatio = 0.5,
    cellSizePt = 22.0,
    axisAnglesDeg = [~90.0, 30.0, 150.0],
    focusRings = 3,
    defaultNodeSize = {width = 18.0, height = 18.0},
    nodeSize = fn _ => {width = 18.0, height = 18.0},
    limits = GraphVizLimits.defaultLimits
  }

  val defaultFocusOptions : options = {
    mode = FocusConcentric,
    nodeOrder = OrderDegree,
    linearAxis = LinearHorizontal,
    arcSide = ArcByDirection,
    hivePartition = HiveByDegreeRole,
    focusMode = FocusPageRank,
    edgeWeight = fn _ => 1.0,
    nodeMetric = NONE,
    nodeSepPt = 14.0,
    ringSepPt = 44.0,
    innerRadiusPt = 36.0,
    outerRadiusPt = 160.0,
    chordRadiusPt = 110.0,
    chordThicknessPt = 14.0,
    chordGapDeg = 3.0,
    proportionalSectors = true,
    arcHeightRatio = 0.5,
    cellSizePt = 22.0,
    axisAnglesDeg = [~90.0, 30.0, 150.0],
    focusRings = 3,
    defaultNodeSize = {width = 20.0, height = 20.0},
    nodeSize = fn _ => {width = 20.0, height = 20.0},
    limits = GraphVizLimits.defaultLimits
  }

  (* ---- Validation helpers ---- *)

  fun checkNonNeg (nm : string, x : real) : unit =
    if not (Real.isFinite x) orelse x < 0.0 then
      GraphError.fail (GraphError.InvalidArgument, "GraphRelational: invalid " ^ nm)
    else ()

  fun checkPos (nm : string, x : real) : unit =
    if not (Real.isFinite x) orelse x <= 0.0 then
      GraphError.fail (GraphError.InvalidArgument, "GraphRelational: " ^ nm ^ " must be positive")
    else ()

  fun validateOptions (opts : options) : unit =
    (checkNonNeg ("nodeSepPt", #nodeSepPt opts);
     checkPos ("ringSepPt", #ringSepPt opts);
     checkNonNeg ("innerRadiusPt", #innerRadiusPt opts);
     checkPos ("outerRadiusPt", #outerRadiusPt opts);
     checkPos ("chordRadiusPt", #chordRadiusPt opts);
     checkPos ("chordThicknessPt", #chordThicknessPt opts);
     checkNonNeg ("chordGapDeg", #chordGapDeg opts);
     checkNonNeg ("arcHeightRatio", #arcHeightRatio opts);
     checkPos ("cellSizePt", #cellSizePt opts);
     if #focusRings opts < 1 then
       GraphError.fail (GraphError.InvalidArgument, "GraphRelational: focusRings must be >= 1")
     else ();
     if List.exists (fn a => not (Real.isFinite a)) (#axisAnglesDeg opts) then
       GraphError.fail (GraphError.InvalidArgument, "GraphRelational: non-finite axis angle")
     else ();
     if not (Real.isFinite (#width (#defaultNodeSize opts)))
        orelse #width (#defaultNodeSize opts) <= 0.0
        orelse not (Real.isFinite (#height (#defaultNodeSize opts)))
        orelse #height (#defaultNodeSize opts) <= 0.0
     then GraphError.fail (GraphError.InvalidArgument, "GraphRelational: invalid defaultNodeSize")
     else ())

  fun safeRealCompare (a : real, b : real) : order =
    if Real.isNan a then (if Real.isNan b then EQUAL else GREATER)
    else if Real.isNan b then LESS
    else Real.compare (a, b)

  fun sanitizeWeight (w : real) : real =
    if Real.isFinite w andalso w > 0.0 then w else 1.0

  fun sanitizeSize (opts : options, nid : Graph.node_id) : G.size =
    let
      val s = #nodeSize opts nid
      val dw = #width (#defaultNodeSize opts)
      val dh = #height (#defaultNodeSize opts)
      val w = if Real.isFinite (#width s) andalso #width s > 0.0 then #width s else dw
      val h = if Real.isFinite (#height s) andalso #height s > 0.0 then #height s else dh
    in
      {width = w, height = h}
    end

  (* ---- Seriation / Node Ordering ---- *)

  fun seriateDense (ord : node_order, csr : GraphCsr.t, denseToNode : Graph.node_id vector,
                    edgeWeightFn : Graph.edge_id -> real,
                    edgeVec : (Graph.edge_id * {src : Graph.node_id, dst : Graph.node_id, data : 'e, directed : bool}) vector)
      : int list =
    let
      val n = GraphCsr.nodeCount csr
      val m = GraphCsr.edgeCount csr
      val uvw = GraphCsr.undirectedView (GraphCsr.fullView csr)
      val strength = Array.array (n, 0.0)
      val () =
        let
          fun acc ei =
            if ei >= m then ()
            else
              let
                val (eid, _) = Vector.sub (edgeVec, ei)
                val (u, v) = GraphCsr.edgeEndpoints (csr, ei)
                val w = sanitizeWeight (edgeWeightFn eid)
              in
                Array.update (strength, u, Array.sub (strength, u) + w);
                if u <> v then Array.update (strength, v, Array.sub (strength, v) + w) else ();
                acc (ei + 1)
              end
        in
          acc 0
        end
    in
      if n <= 1 then List.tabulate (n, fn i => i)
      else
        case ord of
          OrderInput => List.tabulate (n, fn i => i)
        | OrderDegree =>
            ListSort.sort (fn (a, b) =>
              case safeRealCompare (Array.sub (strength, b), Array.sub (strength, a)) of
                EQUAL => Int.compare (a, b)
              | cmp => cmp) (List.tabulate (n, fn i => i))
        | OrderCustom keyFn =>
            ListSort.sort (fn (a, b) =>
              let
                val ka = keyFn (Vector.sub (denseToNode, a))
                val kb = keyFn (Vector.sub (denseToNode, b))
                val fa = if Real.isFinite ka then ka else 0.0
                val fb = if Real.isFinite kb then kb else 0.0
              in
                case safeRealCompare (fa, fb) of
                  EQUAL => Int.compare (a, b)
                | cmp => cmp
              end) (List.tabulate (n, fn i => i))
        | OrderCommunity =>
            let
              val part = GraphCommunity.louvain GraphCommunity.defaultCommunity uvw
              val commOf = #communityOf part
              val commSizes = Array.array (#count part, 0)
              val () = Vector.app (fn c =>
                if c >= 0 andalso c < #count part then
                  Array.update (commSizes, c, Array.sub (commSizes, c) + 1)
                else ()) commOf
            in
              ListSort.sort (fn (a, b) =>
                let
                  val ca = Vector.sub (commOf, a)
                  val cb = Vector.sub (commOf, b)
                in
                  if ca <> cb then
                    let
                      val sa = if ca >= 0 then Array.sub (commSizes, ca) else 0
                      val sb = if cb >= 0 then Array.sub (commSizes, cb) else 0
                    in
                      case Int.compare (sb, sa) of
                        EQUAL => Int.compare (ca, cb)
                      | cmp => cmp
                    end
                  else
                    case safeRealCompare (Array.sub (strength, b), Array.sub (strength, a)) of
                      EQUAL => Int.compare (a, b)
                    | cmp => cmp
                end) (List.tabulate (n, fn i => i))
            end
        | OrderRcm =>
            let
              val triplets =
                let
                  fun build (ei, acc) =
                    if ei >= m then acc
                    else
                      let
                        val (u, v) = GraphCsr.edgeEndpoints (csr, ei)
                        val (eid, _) = Vector.sub (edgeVec, ei)
                        val w = sanitizeWeight (edgeWeightFn eid)
                      in
                        if u = v then build (ei + 1, acc)
                        else build (ei + 1, (u, v, w) :: (v, u, w) :: acc)
                      end
                in
                  build (0, [])
                end
              val mat = SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = triplets}
              val ordVec = SparseOrder.rcmOrder mat
            in
              Vector.foldr (op ::) [] ordVec
            end
        | OrderSpectral =>
            let
              fun degreeFallback () =
                ListSort.sort (fn (a, b) =>
                  case safeRealCompare (Array.sub (strength, b), Array.sub (strength, a)) of
                    EQUAL => Int.compare (a, b)
                  | cmp => cmp) (List.tabulate (n, fn i => i))
            in
              if m = 0 orelse n = 2 then degreeFallback ()
              else
                (let
                   val diagW = Array.array (n, 0.0)
                   val entriesRef = ref ([] : (int * int * real) list)
                   val () =
                     let
                       fun addE ei =
                         if ei >= m then ()
                         else
                           let
                             val (u, v) = GraphCsr.edgeEndpoints (csr, ei)
                             val (eid, _) = Vector.sub (edgeVec, ei)
                             val w = sanitizeWeight (edgeWeightFn eid)
                           in
                             if u <> v then
                               (Array.update (diagW, u, Array.sub (diagW, u) + w);
                                Array.update (diagW, v, Array.sub (diagW, v) + w);
                                entriesRef := (u, v, ~w) :: (v, u, ~w) :: !entriesRef)
                             else ();
                             addE (ei + 1)
                           end
                     in
                       addE 0
                     end
                   val () =
                     let
                       fun addDiag i =
                         if i >= n then ()
                         else
                           let val d = Array.sub (diagW, i)
                           in
                             entriesRef := (i, i, if d > 0.0 andalso Real.isFinite d then d else 1.0) :: !entriesRef;
                             addDiag (i + 1)
                           end
                     in
                       addDiag 0
                     end
                   val lap = SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = !entriesRef}
                   val kReq = Int.min (2, n)
                   val eig = SparseEigen.eigsh {
                     k = kReq, which = SparseEigen.SmallestAlg, tol = 1.0e~8,
                     maxIter = Int.min (2000, Int.max (200, 4 * n)), ncv = NONE,
                     mode = SparseEigen.ModeRegular, seed = 0w17
                   } {a = lap, b = NONE}
                   val vecsTen = #vectors eig
                   val nCols =
                     case Tensor.shape vecsTen of
                       [_, c] => c
                     | _ => 0
                 in
                   if nCols <= 0 then degreeFallback ()
                   else
                     let
                       val colIdx = if nCols >= 2 then 1 else 0
                       val fiedler = Tensor.toVector (Tensor.contiguous (Tensor.slice (vecsTen, [Tensor.All, Tensor.Idx colIdx])))
                     in
                       if Vector.length fiedler < n then degreeFallback ()
                       else
                         ListSort.sort (fn (a, b) =>
                           let
                             val fa0 = Vector.sub (fiedler, a)
                             val fb0 = Vector.sub (fiedler, b)
                             val fa = if Real.isFinite fa0 then fa0 else 0.0
                             val fb = if Real.isFinite fb0 then fb0 else 0.0
                           in
                             case safeRealCompare (fa, fb) of
                               EQUAL => Int.compare (a, b)
                             | cmp => cmp
                           end) (List.tabulate (n, fn i => i))
                     end
                 end
                 handle _ => degreeFallback ())
            end
    end

  fun seriate (ord : node_order) (g : ('n, 'e) Graph.t) : Graph.node_id list =
    let
      val n = Graph.nodeCount g
      val m = Graph.edgeCount g
      val () = GraphVizLimits.checkNodes (GraphVizLimits.defaultLimits, n)
      val () = GraphVizLimits.checkEdges (GraphVizLimits.defaultLimits, m)
    in
      if n = 0 then []
      else
        let
          val {csr, denseToNode, ...} = Graph.toCsrWithMap (fn _ => 1.0) g
          val edgeVec = Vector.fromList (Graph.edges g)
          val ordDense = seriateDense (ord, csr, denseToNode, fn _ => 1.0, edgeVec)
        in
          List.map (fn u => Vector.sub (denseToNode, u)) ordDense
        end
    end

  (* ---- Sector contour helper for ChordDiagram ---- *)

  fun chordSectorContour (ctr : G.point, r0 : real, r1 : real, a0 : real, a1 : real) : G.segment list list =
    let
      val sweep = a1 - a0
      val absSw = Real.abs sweep
    in
      if absSw >= 2.0 * Math.pi - 1.0e~4 then
        DrawPath.circle (ctr, r1) @ DrawPath.circle (ctr, r0)
      else
        let
          val isSweep = sweep >= 0.0
          val large = absSw > Math.pi
          fun ptOn (r, a) = G.pt (#x ctr + r * Math.cos a, #y ctr + r * Math.sin a)
          val pO0 = ptOn (r1, a0)
          val pO1 = ptOn (r1, a1)
          val pI1 = ptOn (r0, a1)
          val pI0 = ptOn (r0, a0)
          val outerArc = G.SegArc {from = pO0, rx = r1, ry = r1, xAxisRotationDeg = 0.0,
                                   largeArc = large, sweep = isSweep, to = pO1}
          val innerArc = G.SegArc {from = pI1, rx = r0, ry = r0, xAxisRotationDeg = 0.0,
                                   largeArc = large, sweep = not isSweep, to = pI0}
        in
          [[outerArc, G.SegLine (pO1, pI1), innerArc, G.SegLine (pI0, pO0)]]
        end
    end

  fun chordRibbonContour (ctr : G.point, r : real,
                          u0 : real, u1 : real,
                          v0 : real, v1 : real) : G.segment list list =
    let
      fun ptOn a = G.pt (#x ctr + r * Math.cos a, #y ctr + r * Math.sin a)
      val pu0 = ptOn u0
      val pu1 = ptOn u1
      val pv0 = ptOn v0
      val pv1 = ptOn v1
      val arcU = G.SegArc {
        from = pu0, rx = r, ry = r, xAxisRotationDeg = 0.0,
        largeArc = Real.abs (u1 - u0) > Math.pi, sweep = (u1 >= u0), to = pu1
      }
      val arcV = G.SegArc {
        from = pv0, rx = r, ry = r, xAxisRotationDeg = 0.0,
        largeArc = Real.abs (v1 - v0) > Math.pi, sweep = (v1 >= v0), to = pv1
      }
      val bez1 = G.SegQuad (pu1, ctr, pv0)
      val bez2 = G.SegQuad (pv1, ctr, pu0)
    in
      [[arcU, bez1, arcV, bez2]]
    end

  (* ---- Main layout engine ---- *)

  fun layoutWithResult (opts : options) (g : ('n, 'e) Graph.t) : result =
    let
      val () = validateOptions opts
      val n = Graph.nodeCount g
      val m = Graph.edgeCount g
      val () = GraphVizLimits.checkNodes (#limits opts, n)
      val () = GraphVizLimits.checkEdges (#limits opts, m)
      val () =
        case (#mode opts, #focusMode opts) of
          (FocusConcentric, FocusEgo egoId) =>
            if Graph.hasNode (g, egoId) then ()
            else GraphError.fail (GraphError.InvalidNode, "GraphRelational: missing FocusEgo node")
        | _ => ()
    in
      if n = 0 then
        {
          layout = GraphGeom.emptyLayout,
          order = [],
          chordSectors = [],
          chordRibbons = [],
          matrixCells = [],
          ringAssignments = []
        }
      else
        let
          val {csr, nodeToDense, denseToNode} = Graph.toCsrWithMap (fn _ => 1.0) g
          val edgeList = Graph.edges g
          val edgeVec = Vector.fromList edgeList
          val nodeSizes = Vector.tabulate (n, fn u => sanitizeSize (opts, Vector.sub (denseToNode, u)))
          val ordDense = seriateDense (#nodeOrder opts, csr, denseToNode, #edgeWeight opts, edgeVec)
          val ordNids = List.map (fn u => Vector.sub (denseToNode, u)) ordDense
          val posInOrd = Array.array (n, 0)
          val () =
            let
              fun mark (i, []) = ()
                | mark (i, u :: rest) = (Array.update (posInOrd, u, i); mark (i + 1, rest))
            in
              mark (0, ordDense)
            end

          val edgeW = Vector.tabulate (m, fn ei =>
            let val (eid, _) = Vector.sub (edgeVec, ei)
            in sanitizeWeight (#edgeWeight opts eid) end)
          val degW = Array.array (n, 0.0)
          val () =
            let
              fun acc ei =
                if ei >= m then ()
                else
                  let
                    val (u, v) = GraphCsr.edgeEndpoints (csr, ei)
                    val w = Vector.sub (edgeW, ei)
                  in
                    Array.update (degW, u, Array.sub (degW, u) + w);
                    if u <> v then Array.update (degW, v, Array.sub (degW, v) + w) else ();
                    acc (ei + 1)
                  end
            in
              acc 0
            end

          val nodeGeomRef = ref ([] : GraphGeom.node_geom list)
          val edgeGeomRef = ref ([] : GraphGeom.edge_geom list)
          val chordSectorsRef = ref ([] : chord_sector list)
          val chordRibbonsRef = ref ([] : chord_ribbon list)
          val matrixCellsRef = ref ([] : matrix_cell list)
          val ringsRef = ref ([] : (Graph.node_id * int) list)

          val () =
            case #mode opts of
              ArcLinear =>
                let
                  val horiz = case #linearAxis opts of LinearHorizontal => true | LinearVertical => false
                  val sep = #nodeSepPt opts
                  val posX = Array.array (n, 0.0)
                  val posY = Array.array (n, 0.0)
                  val () =
                    let
                      fun place ([], _, _) = ()
                        | place (u :: rest, cursor, prevAlong) =
                            let
                              val sz = Vector.sub (nodeSizes, u)
                              val along = if horiz then #width sz else #height sz
                              val coord =
                                if prevAlong < 0.0 then 0.5 * along
                                else cursor + sep + 0.5 * along
                            in
                              if horiz then (Array.update (posX, u, coord); Array.update (posY, u, 0.0))
                              else (Array.update (posX, u, 0.0); Array.update (posY, u, coord));
                              place (rest, coord + 0.5 * along, along)
                            end
                    in
                      place (ordDense, 0.0, ~1.0)
                    end
                  val ngs = List.tabulate (n, fn u =>
                    let
                      val nid = Vector.sub (denseToNode, u)
                      val cx = Array.sub (posX, u)
                      val cy = Array.sub (posY, u)
                      val sz = Vector.sub (nodeSizes, u)
                      val hw = 0.5 * #width sz
                      val hh = 0.5 * #height sz
                    in
                      {
                        node = nid,
                        box = {minX = cx - hw, minY = cy - hh, maxX = cx + hw, maxY = cy + hh},
                        center = G.pt (cx, cy),
                        shape = GraphShape.Circle
                      }
                    end)
                  val ngVec = Vector.fromList ngs
                  val ratio = #arcHeightRatio opts
                  val egs = List.tabulate (m, fn ei =>
                    let
                      val (eid, {src, dst, ...}) = Vector.sub (edgeVec, ei)
                      val su = nodeToDense src
                      val dv = nodeToDense dst
                      val sng = Vector.sub (ngVec, su)
                      val dng = Vector.sub (ngVec, dv)
                      val sc = #center sng
                      val dc = #center dng
                      val sign =
                        case #arcSide opts of
                          ArcAbove => ~1.0
                        | ArcBelow => 1.0
                        | ArcAlternate => if ei mod 2 = 0 then ~1.0 else 1.0
                        | ArcByDirection =>
                            if Array.sub (posInOrd, su) <= Array.sub (posInOrd, dv) then ~1.0 else 1.0
                    in
                      if su = dv then
                        let
                          val sz = Vector.sub (nodeSizes, su)
                          val r = 0.5 * Real.max (#width sz, #height sz)
                          val p0 = G.pt (#x sc - 0.3 * r, #y sc + sign * r)
                          val p1 = G.pt (#x sc + 0.3 * r, #y sc + sign * r)
                          val c1 = G.pt (#x sc - r - 10.0, #y sc + sign * (r + 24.0))
                          val c2 = G.pt (#x sc + r + 10.0, #y sc + sign * (r + 24.0))
                        in
                          {edge = eid, segments = [G.SegCubic (p0, c1, c2, p1)],
                           bendPoints = [c1, c2], junctionPoints = [],
                           srcPort = NONE, dstPort = NONE}
                        end
                      else
                        let
                          val span = G.dist (sc, dc)
                          val bulge = Real.max (18.0, span * ratio)
                          val mid = G.lerpPt 0.5 (sc, dc)
                          val ctrl =
                            if horiz then G.pt (#x mid, #y mid + sign * bulge)
                            else G.pt (#x mid + sign * bulge, #y mid)
                          val pStart = GraphShape.clipSegmentToShape {
                            shape = #shape sng, box = #box sng, insidePt = sc, outsidePt = ctrl
                          }
                          val pEnd = GraphShape.clipSegmentToShape {
                            shape = #shape dng, box = #box dng, insidePt = dc, outsidePt = ctrl
                          }
                        in
                          {edge = eid, segments = [G.SegQuad (pStart, ctrl, pEnd)],
                           bendPoints = [ctrl], junctionPoints = [],
                           srcPort = NONE, dstPort = NONE}
                        end
                    end)
                in
                  nodeGeomRef := ngs;
                  edgeGeomRef := egs
                end

            | ChordDiagram =>
                let
                  val rInner = #chordRadiusPt opts
                  val rOuter = rInner + #chordThicknessPt opts
                  val ctr = G.pt (rOuter + 10.0, rOuter + 10.0)
                  val rawGapRad = (#chordGapDeg opts) * Math.pi / 180.0
                  val gapRad = Real.min (rawGapRad, Math.pi / Real.fromInt (Int.max (1, n)))
                  val totGap = Real.fromInt n * gapRad
                  val availAngle = Real.max (0.2, 2.0 * Math.pi - totGap)
                  val rawWeights = Vector.tabulate (n, fn u =>
                    if #proportionalSectors opts then
                      let val dw = Array.sub (degW, u)
                      in if Real.isFinite dw andalso dw > 0.5 then dw else 0.5 end
                    else 1.0)
                  val maxW = Vector.foldl Real.max 1.0 rawWeights
                  val weights = Vector.map (fn w => w / maxW) rawWeights
                  val sumW = Vector.foldl op+ 0.0 weights
                  val secStart = Array.array (n, 0.0)
                  val secEnd = Array.array (n, 0.0)
                  val secCursor = Array.array (n, 0.0)
                  val () =
                    let
                      fun alloc ([], _) = ()
                        | alloc (u :: rest, curA) =
                            let
                              val frac = Vector.sub (weights, u) / Real.max (1.0e~12, sumW)
                              val span = availAngle * frac
                              val a0 = curA
                              val a1 = curA + span
                            in
                              Array.update (secStart, u, a0);
                              Array.update (secEnd, u, a1);
                              Array.update (secCursor, u, a0);
                              alloc (rest, a1 + gapRad)
                            end
                    in
                      alloc (ordDense, ~Math.pi / 2.0)
                    end

                  val sectors = List.map (fn u =>
                    {
                      node = Vector.sub (denseToNode, u),
                      center = ctr,
                      innerRadius = rInner,
                      outerRadius = rOuter,
                      startAngleRad = Array.sub (secStart, u),
                      endAngleRad = Array.sub (secEnd, u),
                      totalWeight = Array.sub (degW, u)
                    }) ordDense
                  val ngs = List.tabulate (n, fn u =>
                    let
                      val nid = Vector.sub (denseToNode, u)
                      val a0 = Array.sub (secStart, u)
                      val a1 = Array.sub (secEnd, u)
                      val contours = chordSectorContour (ctr, rInner, rOuter, a0, a1)
                      val box =
                        case G.contoursBounds contours of
                          G.Box b => b
                        | G.EmptyBox => {minX = #x ctr - rOuter, minY = #y ctr - rOuter,
                                         maxX = #x ctr + rOuter, maxY = #y ctr + rOuter}
                      val midA = 0.5 * (a0 + a1)
                      val rMid = 0.5 * (rInner + rOuter)
                    in
                      {
                        node = nid,
                        box = box,
                        center = G.pt (#x ctr + rMid * Math.cos midA, #y ctr + rMid * Math.sin midA),
                        shape = GraphShape.CustomContours contours
                      }
                    end)

                  (* Allocate proportional sub-arcs for each edge ribbon *)
                  val ribbonsRev = ref ([] : chord_ribbon list)
                  val egs = List.tabulate (m, fn ei =>
                    let
                      val (eid, {src, dst, ...}) = Vector.sub (edgeVec, ei)
                      val su = nodeToDense src
                      val dv = nodeToDense dst
                      val w = Vector.sub (edgeW, ei)
                      val totU =
                        let val d0 = Array.sub (degW, su)
                        in if Real.isFinite d0 andalso d0 > 1.0e~12 then d0 else 1.0 end
                      val spanU = Array.sub (secEnd, su) - Array.sub (secStart, su)
                      val fracU = Real.min (1.0, w / totU)
                      val du = spanU * fracU
                      val u0 = Array.sub (secCursor, su)
                      val u1 = Real.min (Array.sub (secEnd, su), u0 + du)
                      val () = Array.update (secCursor, su, u1)
                      val (ru0, ru1, v0, v1) =
                        if su = dv then
                          let val uSplit = 0.5 * (u0 + u1)
                          in (u0, uSplit, uSplit, u1) end
                        else
                          let
                            val totV =
                              let val d0 = Array.sub (degW, dv)
                              in if Real.isFinite d0 andalso d0 > 1.0e~12 then d0 else 1.0 end
                            val spanV = Array.sub (secEnd, dv) - Array.sub (secStart, dv)
                            val dvAng = spanV * Real.min (1.0, w / totV)
                            val s0 = Array.sub (secCursor, dv)
                            val s1 = Real.min (Array.sub (secEnd, dv), s0 + dvAng)
                            val () = Array.update (secCursor, dv, s1)
                          in
                            (u0, u1, s0, s1)
                          end
                      val ribContours = chordRibbonContour (ctr, rInner, ru0, ru1, v0, v1)
                      val () = ribbonsRev := {
                        edge = eid, src = src, dst = dst, weight = w, contours = ribContours
                      } :: !ribbonsRev
                      val uMid = 0.5 * (ru0 + ru1)
                      val vMid = 0.5 * (v0 + v1)
                      val p0 = G.pt (#x ctr + rInner * Math.cos uMid, #y ctr + rInner * Math.sin uMid)
                      val p1 = G.pt (#x ctr + rInner * Math.cos vMid, #y ctr + rInner * Math.sin vMid)
                      val ctrl =
                        if su = dv then
                          G.pt (#x ctr + 0.4 * rInner * Math.cos uMid, #y ctr + 0.4 * rInner * Math.sin uMid)
                        else G.lerpPt 0.72 (G.lerpPt 0.5 (p0, p1), ctr)
                    in
                      {
                        edge = eid,
                        segments = [G.SegQuad (p0, ctrl, p1)],
                        bendPoints = [ctrl],
                        junctionPoints = [],
                        srcPort = NONE,
                        dstPort = NONE
                      }
                    end)
                in
                  nodeGeomRef := ngs;
                  edgeGeomRef := egs;
                  chordSectorsRef := sectors;
                  chordRibbonsRef := List.rev (!ribbonsRev)
                end

            | HivePlot =>
                let
                  val anglesDeg =
                    case #axisAnglesDeg opts of
                      [] => [~90.0, 30.0, 150.0]
                    | [a] => [a, a + 180.0]
                    | xs => xs
                  val axisVec = Vector.fromList (List.map (fn d => d * Math.pi / 180.0) anglesDeg)
                  val kAxes = Vector.length axisVec
                  val uvw = GraphCsr.undirectedView (GraphCsr.fullView csr)

                  val axisOf = Array.array (n, 0)
                  val () =
                    case #hivePartition opts of
                      HiveCustom f =>
                        let
                          fun assign u =
                            if u >= n then ()
                            else
                              let val a = (f (Vector.sub (denseToNode, u))) mod kAxes
                                  val aPos = if a < 0 then a + kAxes else a
                              in Array.update (axisOf, u, aPos); assign (u + 1) end
                        in
                          assign 0
                        end
                    | HiveByCommunity =>
                        let
                          val part = GraphCommunity.louvain GraphCommunity.defaultCommunity uvw
                          val cOf = #communityOf part
                          fun assign u =
                            if u >= n then ()
                            else
                              let val c = Int.max (0, Vector.sub (cOf, u))
                              in Array.update (axisOf, u, c mod kAxes); assign (u + 1) end
                        in
                          assign 0
                        end
                    | HiveByDegreeRole =>
                        let
                          val byDeg = ListSort.sort (fn (a, b) =>
                            case safeRealCompare (Array.sub (degW, a), Array.sub (degW, b)) of
                              EQUAL => Int.compare (a, b)
                            | cmp => cmp) (List.tabulate (n, fn i => i))
                          fun assign (idx, []) = ()
                            | assign (idx, u :: rest) =
                                let val ax = Real.floor (Real.fromInt idx * Real.fromInt kAxes / Real.fromInt (Int.max (1, n)))
                                in Array.update (axisOf, u, Int.max (0, Int.min (kAxes - 1, ax))); assign (idx + 1, rest) end
                        in
                          assign (0, byDeg)
                        end

                  (* Sort nodes along each axis by nodeMetric or degree/order *)
                  val metricVal = Array.tabulate (n, fn u =>
                    case #nodeMetric opts of
                      SOME mf =>
                        let val v = mf (Vector.sub (denseToNode, u))
                        in if Real.isFinite v then v else 0.0 end
                    | NONE => Array.sub (degW, u))

                  val axisLists = Array.array (kAxes, ([] : int list))
                  val () =
                    let
                      fun push u =
                        if u >= n then ()
                        else
                          let val ax = Array.sub (axisOf, u)
                          in Array.update (axisLists, ax, u :: Array.sub (axisLists, ax)); push (u + 1) end
                    in
                      push 0
                    end

                  val rIn = #innerRadiusPt opts
                  val rOut = Real.max (rIn + 20.0, #outerRadiusPt opts)
                  val posX = Array.array (n, 0.0)
                  val posY = Array.array (n, 0.0)
                  val () =
                    let
                      fun placeAxis ax =
                        if ax >= kAxes then ()
                        else
                          let
                            val raw = Array.sub (axisLists, ax)
                            val sorted = ListSort.sort (fn (a, b) =>
                              case safeRealCompare (Array.sub (metricVal, a), Array.sub (metricVal, b)) of
                                EQUAL => Int.compare (Array.sub (posInOrd, a), Array.sub (posInOrd, b))
                              | cmp => cmp) raw
                            val cnt = List.length sorted
                            val ang = Vector.sub (axisVec, ax)
                            fun go (_, []) = ()
                              | go (i, u :: rest) =
                                  let
                                    val t = if cnt <= 1 then 0.5 else Real.fromInt i / Real.fromInt (cnt - 1)
                                    val r = rIn + t * (rOut - rIn)
                                  in
                                    Array.update (posX, u, r * Math.cos ang);
                                    Array.update (posY, u, r * Math.sin ang);
                                    go (i + 1, rest)
                                  end
                          in
                            go (0, sorted);
                            placeAxis (ax + 1)
                          end
                    in
                      placeAxis 0
                    end

                  val ngs = List.tabulate (n, fn u =>
                    let
                      val nid = Vector.sub (denseToNode, u)
                      val cx = Array.sub (posX, u)
                      val cy = Array.sub (posY, u)
                      val sz = Vector.sub (nodeSizes, u)
                      val hw = 0.5 * #width sz
                      val hh = 0.5 * #height sz
                    in
                      {
                        node = nid,
                        box = {minX = cx - hw, minY = cy - hh, maxX = cx + hw, maxY = cy + hh},
                        center = G.pt (cx, cy),
                        shape = GraphShape.Circle
                      }
                    end)
                  val ngVec = Vector.fromList ngs
                  val egs = List.tabulate (m, fn ei =>
                    let
                      val (eid, {src, dst, ...}) = Vector.sub (edgeVec, ei)
                      val su = nodeToDense src
                      val dv = nodeToDense dst
                      val sng = Vector.sub (ngVec, su)
                      val dng = Vector.sub (ngVec, dv)
                      val sc = #center sng
                      val dc = #center dng
                      val axU = Array.sub (axisOf, su)
                      val axV = Array.sub (axisOf, dv)
                    in
                      if su = dv then
                        {edge = eid, segments = [G.SegLine (sc, dc)], bendPoints = [],
                         junctionPoints = [], srcPort = NONE, dstPort = NONE}
                      else
                        let
                          val mid = G.lerpPt 0.5 (sc, dc)
                          val ctrl =
                            if axU = axV then
                              let
                                val ang = Vector.sub (axisVec, axU)
                                val perp = G.vec (~(Math.sin ang), Math.cos ang)
                                val bulge = Real.max (18.0, 0.35 * G.dist (sc, dc))
                              in
                                G.addVec (mid, G.scaleVec (bulge, perp))
                              end
                            else G.lerpPt 0.45 (mid, G.origin)
                          val pStart = GraphShape.clipSegmentToShape {
                            shape = #shape sng, box = #box sng, insidePt = sc, outsidePt = ctrl
                          }
                          val pEnd = GraphShape.clipSegmentToShape {
                            shape = #shape dng, box = #box dng, insidePt = dc, outsidePt = ctrl
                          }
                        in
                          {edge = eid, segments = [G.SegQuad (pStart, ctrl, pEnd)],
                           bendPoints = [ctrl], junctionPoints = [],
                           srcPort = NONE, dstPort = NONE}
                        end
                    end)
                in
                  nodeGeomRef := ngs;
                  edgeGeomRef := egs
                end

            | AdjMatrix =>
                let
                  val cSz = #cellSizePt opts
                  val nSz = 0.85 * cSz
                  val ngs = List.tabulate (n, fn u =>
                    let
                      val nid = Vector.sub (denseToNode, u)
                      val pIdx = Real.fromInt (Array.sub (posInOrd, u))
                      val x0 = pIdx * cSz
                      val y0 = pIdx * cSz
                      val box = {minX = x0 + 0.075 * cSz, minY = y0 + 0.075 * cSz,
                                 maxX = x0 + 0.075 * cSz + nSz, maxY = y0 + 0.075 * cSz + nSz}
                    in
                      {node = nid, box = box, center = G.boxCenter box, shape = GraphShape.Box}
                    end)
                  val ngVec = Vector.fromList ngs
                  val cellsRev = ref ([] : matrix_cell list)
                  val egs = List.tabulate (m, fn ei =>
                    let
                      val (eid, {src, dst, directed, ...}) = Vector.sub (edgeVec, ei)
                      val su = nodeToDense src
                      val dv = nodeToDense dst
                      val w = Vector.sub (edgeW, ei)
                      val pRow = Real.fromInt (Array.sub (posInOrd, su))
                      val pCol = Real.fromInt (Array.sub (posInOrd, dv))
                      val cellBox = {minX = pCol * cSz, minY = pRow * cSz,
                                     maxX = (pCol + 1.0) * cSz, maxY = (pRow + 1.0) * cSz}
                      val () = cellsRev := {
                        rowNode = src, colNode = dst, edge = eid, weight = w, box = cellBox
                      } :: !cellsRev
                      val () =
                        if not directed andalso su <> dv then
                          let val symBox = {minX = pRow * cSz, minY = pCol * cSz,
                                            maxX = (pRow + 1.0) * cSz, maxY = (pCol + 1.0) * cSz}
                          in
                            cellsRev := {
                              rowNode = dst, colNode = src, edge = eid, weight = w, box = symBox
                            } :: !cellsRev
                          end
                        else ()
                      val sng = Vector.sub (ngVec, su)
                      val dng = Vector.sub (ngVec, dv)
                      val sc = #center sng
                      val dc = #center dng
                      val cellCtr = G.boxCenter cellBox
                    in
                      if su = dv then
                        {edge = eid, segments = [G.SegLine (sc, cellCtr)], bendPoints = [],
                         junctionPoints = [], srcPort = NONE, dstPort = NONE}
                      else
                        let
                          val p0 = GraphShape.clipSegmentToShape {
                            shape = #shape sng, box = #box sng, insidePt = sc, outsidePt = cellCtr
                          }
                          val p1 = GraphShape.clipSegmentToShape {
                            shape = #shape dng, box = #box dng, insidePt = dc, outsidePt = cellCtr
                          }
                        in
                          {edge = eid,
                           segments = [G.SegLine (p0, cellCtr), G.SegLine (cellCtr, p1)],
                           bendPoints = [cellCtr], junctionPoints = [],
                           srcPort = NONE, dstPort = NONE}
                        end
                    end)
                in
                  nodeGeomRef := ngs;
                  edgeGeomRef := egs;
                  matrixCellsRef := List.rev (!cellsRev)
                end

            | FocusConcentric =>
                let
                  val fw = GraphCsr.fullView csr
                  val uvw = GraphCsr.undirectedView fw
                  val ringOf = Array.array (n, 0)
                  val maxRingRef = ref 0
                  val () =
                    case #focusMode opts of
                      FocusEgo egoNid =>
                        let
                          val egoD = nodeToDense egoNid
                          val dist = Array.array (n, ~1)
                          val q = Array.array (n, 0)
                          val hd = ref 0
                          val tl = ref 1
                          val () = (Array.update (dist, egoD, 0); Array.update (q, 0, egoD))
                          fun bfs () =
                            if !hd >= !tl then ()
                            else
                              let
                                val u = Array.sub (q, !hd)
                                val () = hd := !hd + 1
                                val du = Array.sub (dist, u)
                              in
                                GraphCsr.viewFoldOut (fn (v, _, ()) =>
                                  if Array.sub (dist, v) = ~1 then
                                    (Array.update (dist, v, du + 1);
                                     if du + 1 > !maxRingRef then maxRingRef := du + 1 else ();
                                     Array.update (q, !tl, v);
                                     tl := !tl + 1)
                                  else ()) () (uvw, u);
                                bfs ()
                              end
                          val () = bfs ()
                          val unreachRing = !maxRingRef + 1
                          val anyUnreach = ref false
                          fun assign u =
                            if u >= n then ()
                            else
                              let val d = Array.sub (dist, u)
                              in
                                if d >= 0 then Array.update (ringOf, u, d)
                                else (Array.update (ringOf, u, unreachRing); anyUnreach := true);
                                assign (u + 1)
                              end
                        in
                          assign 0;
                          if !anyUnreach then maxRingRef := unreachRing else ()
                        end
                    | fm =>
                        let
                          val scores =
                            case fm of
                              FocusPageRank =>
                                #scores (GraphCentrality.pageRank GraphCentrality.defaultPagerank fw)
                            | FocusBetweenness =>
                                #nodes (GraphCentrality.betweennessExact {normalized = true, weighted = false} uvw)
                            | _ =>
                                Vector.tabulate (n, fn u => Array.sub (degW, u))
                          val ranked = ListSort.sort (fn (a, b) =>
                            case safeRealCompare (Vector.sub (scores, b), Vector.sub (scores, a)) of
                              EQUAL => Int.compare (a, b)
                            | cmp => cmp) (List.tabulate (n, fn i => i))
                          val kRings = Int.min (#focusRings opts, Int.max (1, n))
                        in
                          case ranked of
                            [] => ()
                          | topNode :: rest =>
                              let
                                val () = Array.update (ringOf, topNode, 0)
                                val rem = List.length rest
                                fun assign (idx, []) = ()
                                  | assign (idx, u :: tl) =
                                      let val r = 1 + Real.floor (Real.fromInt idx * Real.fromInt kRings / Real.fromInt (Int.max (1, rem)))
                                          val rClamped = Int.max (1, Int.min (kRings, r))
                                      in
                                        Array.update (ringOf, u, rClamped);
                                        if rClamped > !maxRingRef then maxRingRef := rClamped else ();
                                        assign (idx + 1, tl)
                                      end
                              in
                                assign (0, rest)
                              end
                        end

                  val maxRing = !maxRingRef
                  val ringBuckets = Array.array (maxRing + 1, ([] : int list))
                  val () =
                    let
                      fun fill u =
                        if u >= n then ()
                        else
                          let val r = Array.sub (ringOf, u)
                          in
                            Array.update (ringBuckets, r, u :: Array.sub (ringBuckets, r));
                            ringsRef := (Vector.sub (denseToNode, u), r) :: !ringsRef;
                            fill (u + 1)
                          end
                    in
                      fill 0
                    end

                  val nodeAngle = Array.array (n, 0.0)
                  val posX = Array.array (n, 0.0)
                  val posY = Array.array (n, 0.0)
                  val ringSep = #ringSepPt opts
                  val nodeSep = #nodeSepPt opts
                  val ringRad = Array.array (maxRing + 1, 0.0)
                  val () =
                    let
                      fun placeRing r =
                        if r > maxRing then ()
                        else
                          let
                            val nodesR = Array.sub (ringBuckets, r)
                            val k = List.length nodesR
                          in
                            if k > 0 then
                              let
                                (* Precompute barycenter angle of inner-ring neighbors once per node *)
                                fun baryAngle u =
                                  let
                                    val (sx, sy, cnt) = GraphCsr.viewFoldOut (fn (v, _, (ax, ay, c)) =>
                                      if Array.sub (ringOf, v) < r then
                                        let val ang = Array.sub (nodeAngle, v)
                                        in (ax + Math.cos ang, ay + Math.sin ang, c + 1) end
                                      else (ax, ay, c)) (0.0, 0.0, 0) (uvw, u)
                                  in
                                    if cnt > 0 then Math.atan2 (sy, sx)
                                    else Real.fromInt (Array.sub (posInOrd, u))
                                  end
                                val sorted =
                                  if r = 0 then
                                    ListSort.sort (fn (a, b) =>
                                      Int.compare (Array.sub (posInOrd, a), Array.sub (posInOrd, b))) nodesR
                                  else
                                    let
                                      val keyed = List.map (fn u => (u, baryAngle u)) nodesR
                                      val sortedKeyed = ListSort.sort (fn ((a, ba), (b, bb)) =>
                                        case safeRealCompare (ba, bb) of
                                          EQUAL => Int.compare (a, b)
                                        | cmp => cmp) keyed
                                    in
                                      List.map #1 sortedKeyed
                                    end
                                val sumDiam = List.foldl (fn (u, acc) =>
                                  let val s = Vector.sub (nodeSizes, u)
                                  in acc + Math.sqrt (#width s * #width s + #height s * #height s) + nodeSep end) 0.0 sorted
                                val minR =
                                  if r = 0 andalso k = 1 then 0.0
                                  else Real.max (
                                    (if r = 0 then ringSep * 0.5 else Array.sub (ringRad, r - 1) + ringSep),
                                    sumDiam / (2.0 * Math.pi))
                                val () = Array.update (ringRad, r, minR)
                                val step = 2.0 * Math.pi / Real.fromInt k
                                fun put (_, []) = ()
                                  | put (i, u :: rest) =
                                      let val ang = ~0.5 * Math.pi + Real.fromInt i * step
                                      in
                                        Array.update (nodeAngle, u, ang);
                                        Array.update (posX, u, minR * Math.cos ang);
                                        Array.update (posY, u, minR * Math.sin ang);
                                        put (i + 1, rest)
                                      end
                              in
                                put (0, sorted)
                              end
                            else Array.update (ringRad, r, if r = 0 then 0.0 else Array.sub (ringRad, r - 1) + ringSep);
                            placeRing (r + 1)
                          end
                    in
                      placeRing 0
                    end

                  val ngs = List.tabulate (n, fn u =>
                    let
                      val nid = Vector.sub (denseToNode, u)
                      val cx = Array.sub (posX, u)
                      val cy = Array.sub (posY, u)
                      val sz = Vector.sub (nodeSizes, u)
                      val hw = 0.5 * #width sz
                      val hh = 0.5 * #height sz
                    in
                      {
                        node = nid,
                        box = {minX = cx - hw, minY = cy - hh, maxX = cx + hw, maxY = cy + hh},
                        center = G.pt (cx, cy),
                        shape = GraphShape.Circle
                      }
                    end)
                  val ngVec = Vector.fromList ngs
                  val egs = List.tabulate (m, fn ei =>
                    let
                      val (eid, {src, dst, ...}) = Vector.sub (edgeVec, ei)
                      val su = nodeToDense src
                      val dv = nodeToDense dst
                      val sng = Vector.sub (ngVec, su)
                      val dng = Vector.sub (ngVec, dv)
                    in
                      if su = dv then
                        let val c = #center sng
                        in
                          {edge = eid, segments = [G.SegLine (c, c)], bendPoints = [],
                           junctionPoints = [], srcPort = NONE, dstPort = NONE}
                        end
                      else
                        let
                          val (p0, p1) = GraphShape.clipEdge {
                            srcShape = #shape sng, srcBox = #box sng,
                            dstShape = #shape dng, dstBox = #box dng
                          }
                        in
                          {edge = eid, segments = [G.SegLine (p0, p1)], bendPoints = [],
                           junctionPoints = [], srcPort = NONE, dstPort = NONE}
                        end
                    end)
                in
                  nodeGeomRef := ngs;
                  edgeGeomRef := egs
                end

          val layRaw = GraphGeom.makeLayout {
            nodes = Vector.fromList (!nodeGeomRef),
            ports = Vector.fromList [],
            clusters = Vector.fromList [],
            edges = Vector.fromList (!edgeGeomRef),
            labels = Vector.fromList []
          }
          val (shiftX, shiftY) =
            case #bounds layRaw of
              G.EmptyBox => (0.0, 0.0)
            | G.Box b =>
                if #minX b < 0.0 orelse #minY b < 0.0 then (~(#minX b), ~(#minY b))
                else (0.0, 0.0)
          val hasShift = Real.abs shiftX > 1.0e~12 orelse Real.abs shiftY > 1.0e~12
          val lay =
            if hasShift then GraphGeom.translateLayout (shiftX, shiftY) layRaw
            else layRaw
          val shiftMat = G.translate (shiftX, shiftY)
          fun shiftPt (p : G.point) : G.point = G.pt (#x p + shiftX, #y p + shiftY)
          fun shiftSeg (s : G.segment) : G.segment =
            case s of
              G.SegLine (a, b) => G.SegLine (shiftPt a, shiftPt b)
            | G.SegQuad (a, b, c) => G.SegQuad (shiftPt a, shiftPt b, shiftPt c)
            | G.SegCubic (a, b, c, d) => G.SegCubic (shiftPt a, shiftPt b, shiftPt c, shiftPt d)
            | G.SegArc a =>
                G.SegArc {
                  from = shiftPt (#from a), rx = #rx a, ry = #ry a,
                  xAxisRotationDeg = #xAxisRotationDeg a,
                  largeArc = #largeArc a, sweep = #sweep a, to = shiftPt (#to a)
                }
          val chordSectorsOut =
            if not hasShift then !chordSectorsRef
            else List.map (fn cs => {
              node = #node cs,
              center = shiftPt (#center cs),
              innerRadius = #innerRadius cs,
              outerRadius = #outerRadius cs,
              startAngleRad = #startAngleRad cs,
              endAngleRad = #endAngleRad cs,
              totalWeight = #totalWeight cs
            }) (!chordSectorsRef)
          val chordRibbonsOut =
            if not hasShift then !chordRibbonsRef
            else List.map (fn cr => {
              edge = #edge cr,
              src = #src cr,
              dst = #dst cr,
              weight = #weight cr,
              contours = List.map (List.map shiftSeg) (#contours cr)
            }) (!chordRibbonsRef)
          val matrixCellsOut =
            if not hasShift then !matrixCellsRef
            else List.map (fn mc => {
              rowNode = #rowNode mc,
              colNode = #colNode mc,
              edge = #edge mc,
              weight = #weight mc,
              box = G.applyBox (shiftMat, #box mc)
            }) (!matrixCellsRef)
        in
          {
            layout = lay,
            order = ordNids,
            chordSectors = chordSectorsOut,
            chordRibbons = chordRibbonsOut,
            matrixCells = matrixCellsOut,
            ringAssignments = ListSort.sort (fn ((a, _), (b, _)) => Int.compare (a, b)) (!ringsRef)
          }
        end
    end

  fun layout opts g = #layout (layoutWithResult opts g)
end
