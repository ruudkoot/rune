(* Statistical relational graph layouts (ggraph): arc/linear diagrams, weighted
   chord diagrams with ribbon Bezier arcs, hive plots, seriated adjacency
   matrices, and focus/ego/centrality concentric rings.

   Area: Graphics *)
signature GRAPH_RELATIONAL =
sig
  (* ---- Types ---- *)

  (* Relational diagram layout family.

     Figure: Side-by-side comparison of arc linear, weighted chord, hive plot, and focus centrality ring layouts.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Undirected {
             nodes = [0, 1, 2, 3, 4, 5, 6, 7],
             edges = [
               (0, 1, 2.0), (0, 2, 1.5), (1, 2, 1.0), (2, 3, 2.5),
               (3, 4, 1.0), (4, 5, 2.0), (5, 6, 1.5), (6, 7, 1.0),
               (4, 7, 1.5), (0, 4, 1.0)
             ]
           }
           val pal = #palette VizTheme.publication
           fun renderMode (titleStr, modeVal, ordVal, xOff, yOff) =
             let
               val opts : options = {
                 mode = modeVal,
                 nodeOrder = ordVal,
                 linearAxis = LinearHorizontal,
                 arcSide = ArcByDirection,
                 hivePartition = HiveByCommunity,
                 focusMode = FocusPageRank,
                 edgeWeight = fn eid =>
                   (case Graph.findEdge (g, eid) of SOME info => #data info | NONE => 1.0),
                 nodeMetric = NONE,
                 nodeSepPt = 10.0,
                 ringSepPt = 28.0,
                 innerRadiusPt = 24.0,
                 outerRadiusPt = 92.0,
                 chordRadiusPt = 68.0,
                 chordThicknessPt = 10.0,
                 chordGapDeg = 4.0,
                 proportionalSectors = true,
                 arcHeightRatio = 0.52,
                 cellSizePt = 18.0,
                 axisAnglesDeg = [~90.0, 30.0, 150.0],
                 focusRings = 3,
                 defaultNodeSize = {width = 14.0, height = 14.0},
                 nodeSize = fn _ => {width = 14.0, height = 14.0},
                 limits = GraphVizLimits.defaultLimits
               }
               val res = layoutWithResult opts g
               val lay = GraphGeom.fitToBox ({minX = xOff, minY = yOff + 20.0, maxX = xOff + 185.0, maxY = yOff + 150.0}, {marginPt = 8.0, preserveAspect = true}) (#layout res)
               val sty = {widthPt = 1.0, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
               val eNodes = Vector.foldri (fn (idx, eg : GraphGeom.edge_geom, acc) =>
                 let val col = Vector.sub (pal, idx mod Vector.length pal)
                 in
                   Draw.Stroke {
                     contours = [#segments eg],
                     style = sty,
                     paint = Draw.Solid (Color.withAlpha 0.72 col)
                   } :: acc
                 end) [] (#edges lay)
               val nNodes = Vector.foldri (fn (idx, ng : GraphGeom.node_geom, acc) =>
                 let val col = Vector.sub (pal, idx mod Vector.length pal)
                 in
                   GraphShape.render {
                     shape = #shape ng,
                     box = #box ng,
                     fill = SOME (Draw.Solid col),
                     stroke = SOME (Draw.Solid (Color.fromRgb8 (40, 58, 86))),
                     strokeStyle = sty
                   } :: acc
                 end) [] (#nodes lay)
               val para = FontLayout.layoutParagraph {
                 book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
                 lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
               } titleStr
               val lbl = Draw.Paragraph {
                 origin = Geom2d.pt (xOff + 0.5 * (185.0 - #widthPt para), yOff + 2.0),
                 paragraph = para,
                 paint = Draw.Solid Color.black
               }
             in
               Draw.Group (lbl :: (eNodes @ nNodes))
             end
         in
           {
             widthPt = 400.0,
             heightPt = 330.0,
             background = SOME Color.white,
             root = Draw.Group [
               renderMode ("Arc Diagram (Community)", ArcLinear, OrderCommunity, 10.0, 6.0),
               renderMode ("Weighted Chord Diagram", ChordDiagram, OrderDegree, 205.0, 6.0),
               renderMode ("Hive Plot (3 Axes)", HivePlot, OrderDegree, 10.0, 168.0),
               renderMode ("Focus Centrality Rings", FocusConcentric, OrderDegree, 205.0, 168.0)
             ]
           }
         end *)
  datatype relational_mode =
      ArcLinear       (* Linear node alignment with semicircular/Bezier arc edges. *)
    | ChordDiagram    (* Circular weighted-degree sectors connected by ribbon Bezier arcs. *)
    | HivePlot        (* Radial multi-axis plot partitioned by structural node roles. *)
    | AdjMatrix       (* Seriated adjacency matrix cell layout. *)
    | FocusConcentric (* Ego or centrality-tiered concentric ring layout. *)

  (* Vertex ordering and seriation strategy. *)
  datatype node_order =
      OrderInput                    (* Ascending graph node identifier order. *)
    | OrderDegree                   (* Descending vertex weighted degree/strength. *)
    | OrderCommunity                (* Louvain community grouping ordered by intra-cluster degree. *)
    | OrderRcm                      (* Reverse Cuthill-McKee bandwidth-reducing seriation (`SparseLinAlg.rcmOrder`). *)
    | OrderSpectral                 (* Spectral Fiedler vector seriation (`SparseLinAlg.symEigenSmallest`). *)
    | OrderCustom of Graph.node_id -> real (* Ascending custom numeric key. *)

  (* Axis direction for `ArcLinear` node placement. *)
  datatype linear_axis =
      LinearHorizontal (* Place nodes left-to-right along X. *)
    | LinearVertical   (* Place nodes top-to-bottom along Y. *)

  (* Side on which `ArcLinear` curves bulge relative to the linear axis. *)
  datatype arc_side =
      ArcAbove       (* All arcs bulge above (or left of) the axis. *)
    | ArcBelow       (* All arcs bulge below (or right of) the axis. *)
    | ArcAlternate   (* Even-indexed edges bulge above; odd-indexed bulge below. *)
    | ArcByDirection (* Forward edges (`pos(src) < pos(dst)`) above; backward edges below. *)

  (* Partition rule assigning nodes to radial axes in `HivePlot`. *)
  datatype hive_partition =
      HiveByDegreeRole                 (* Partition nodes by degree quantiles across axes. *)
    | HiveByCommunity                  (* Partition nodes by Louvain community modulo axis count. *)
    | HiveCustom of Graph.node_id -> int (* User-supplied axis assignment `(0 .. k-1)`. *)

  (* Ring assignment rule for `FocusConcentric`. *)
  datatype focus_mode =
      FocusEgo of Graph.node_id (* Concentric BFS hop shells centered at the given ego node. *)
    | FocusPageRank             (* Concentric shells ordered by descending PageRank score. *)
    | FocusDegree               (* Concentric shells ordered by descending degree. *)
    | FocusBetweenness          (* Concentric shells ordered by descending Brandes betweenness. *)

  (* Outer arc sector geometry for `ChordDiagram` nodes. *)
  type chord_sector = {
    node : Graph.node_id,
    center : Geom2d.point,
    innerRadius : real,
    outerRadius : real,
    startAngleRad : real,
    endAngleRad : real,
    totalWeight : real
  }

  (* Weighted Bezier ribbon connecting two sector sub-arcs in `ChordDiagram`.

     Figure: Weighted `ChordDiagram` rendering proportional outer `chordSectors` and translucent Bezier `chordRibbons`.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Undirected {
             nodes = [0, 1, 2, 3, 4, 5],
             edges = [
               (0, 1, 3.0), (0, 2, 2.0), (1, 3, 2.5),
               (2, 4, 2.0), (3, 5, 3.0), (4, 5, 1.5),
               (0, 4, 1.5), (1, 5, 1.2)
             ]
           }
           val opts : options = {
             mode = ChordDiagram,
             nodeOrder = OrderDegree,
             linearAxis = LinearHorizontal,
             arcSide = ArcByDirection,
             hivePartition = HiveByDegreeRole,
             focusMode = FocusPageRank,
             edgeWeight = fn eid => (case Graph.findEdge (g, eid) of SOME info => #data info | NONE => 1.0),
             nodeMetric = NONE,
             nodeSepPt = 12.0,
             ringSepPt = 36.0,
             innerRadiusPt = 30.0,
             outerRadiusPt = 110.0,
             chordRadiusPt = 84.0,
             chordThicknessPt = 12.0,
             chordGapDeg = 5.0,
             proportionalSectors = true,
             arcHeightRatio = 0.55,
             cellSizePt = 18.0,
             axisAnglesDeg = [~90.0, 30.0, 150.0],
             focusRings = 3,
             defaultNodeSize = {width = 14.0, height = 14.0},
             nodeSize = fn _ => {width = 14.0, height = 14.0},
             limits = GraphVizLimits.defaultLimits
           }
           val res = layoutWithResult opts g
           val pal = #palette VizTheme.publication
           fun sectorContours (cs : chord_sector) =
             let
               val cx = #x (#center cs) + 170.0
               val cy = #y (#center cs) + 124.0
               val a0 = #startAngleRad cs
               val a1 = #endAngleRad cs
               val rIn = #innerRadius cs
               val rOut = #outerRadius cs
               val k = 12
               val outerPts = List.tabulate (k + 1, fn i =>
                 let val a = a0 + Real.fromInt i / Real.fromInt k * (a1 - a0)
                 in Geom2d.pt (cx + rOut * Math.cos a, cy + rOut * Math.sin a) end)
               val innerPts = List.tabulate (k + 1, fn i =>
                 let val a = a1 - Real.fromInt i / Real.fromInt k * (a1 - a0)
                 in Geom2d.pt (cx + rIn * Math.cos a, cy + rIn * Math.sin a) end)
             in
               DrawPath.polygon (Vector.fromList (outerPts @ innerPts))
             end
           val ribNodes = List.map (fn (cr : chord_ribbon) =>
             let
               val col = Vector.sub (pal, (#src cr) mod Vector.length pal)
               val shifted = Draw.translate (170.0, 124.0) (
                 Draw.FillAndStroke {
                   contours = #contours cr,
                   rule = Draw.NonZero,
                   fill = Draw.Solid (Color.withAlpha 0.36 col),
                   style = {widthPt = 0.6, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
                   stroke = Draw.Solid (Color.withAlpha 0.72 col)
                 })
             in
               shifted
             end) (#chordRibbons res)
           val secNodes = List.map (fn (cs : chord_sector) =>
             let val col = Vector.sub (pal, (#node cs) mod Vector.length pal)
             in
               Draw.FillAndStroke {
                 contours = sectorContours cs,
                 rule = Draw.NonZero,
                 fill = Draw.Solid col,
                 style = {widthPt = 0.8, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
                 stroke = Draw.Solid Color.white
               }
             end) (#chordSectors res)
           val p = FontLayout.layoutParagraph {
             book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
             lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
             wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
           } "Weighted Chord Ribbon Diagram"
           val lbl = Draw.Paragraph {origin = Geom2d.pt (170.0 - 0.5 * #widthPt p, 8.0), paragraph = p, paint = Draw.Solid Color.black}
         in
           {
             widthPt = 340.0,
             heightPt = 236.0,
             background = SOME Color.white,
             root = Draw.Group (lbl :: (ribNodes @ secNodes))
           }
         end *)
  type chord_ribbon = {
    edge : Graph.edge_id,
    src : Graph.node_id,
    dst : Graph.node_id,
    weight : real,
    contours : Geom2d.segment list list
  }

  (* Single occupied cell in an `AdjMatrix` layout. *)
  type matrix_cell = {
    rowNode : Graph.node_id,
    colNode : Graph.node_id,
    edge : Graph.edge_id,
    weight : real,
    box : Geom2d.box
  }

  (* Configuration record for statistical relational graph layouts. *)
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
    defaultNodeSize : Geom2d.size,
    nodeSize : Graph.node_id -> Geom2d.size,
    limits : GraphVizLimits.limits
  }

  (* Detailed relational layout result including node order, chord geometry, and matrix cells. *)
  type result = {
    layout : GraphGeom.layout,
    order : Graph.node_id list,
    chordSectors : chord_sector list,
    chordRibbons : chord_ribbon list,
    matrixCells : matrix_cell list,
    ringAssignments : (Graph.node_id * int) list
  }

  (* ---- Defaults and entry points ---- *)

  (* Default `ArcLinear` options with `OrderCommunity` and `ArcByDirection`.

     Example: `#mode defaultArcOptions = ArcLinear andalso (case #nodeOrder defaultArcOptions of OrderCommunity => true | _ => false)` *)
  val defaultArcOptions : options

  (* Default `ChordDiagram` options with degree-ordered proportional sectors and Bezier ribbons.

     Example: `#mode defaultChordOptions = ChordDiagram andalso #proportionalSectors defaultChordOptions` *)
  val defaultChordOptions : options

  (* Default 3-axis `HivePlot` options partitioned by structural degree role.

     Example: `#mode defaultHiveOptions = HivePlot andalso List.length (#axisAnglesDeg defaultHiveOptions) = 3` *)
  val defaultHiveOptions : options

  (* Default `AdjMatrix` options using `OrderRcm` Reverse Cuthill-McKee seriation.

     Figure: Adjacency matrix seriation comparing unsorted `OrderInput` against Reverse Cuthill-McKee (`OrderRcm`).

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Undirected {
             nodes = [0, 1, 2, 3, 4, 5, 6, 7],
             edges = [
               (0, 5, 1.0), (5, 2, 1.0), (2, 7, 1.0), (7, 1, 1.0),
               (1, 6, 1.0), (6, 3, 1.0), (3, 4, 1.0), (0, 2, 1.0), (5, 7, 1.0)
             ]
           }
           fun mkOpts ord : options = {
             mode = AdjMatrix,
             nodeOrder = ord,
             linearAxis = LinearHorizontal,
             arcSide = ArcByDirection,
             hivePartition = HiveByDegreeRole,
             focusMode = FocusPageRank,
             edgeWeight = fn _ => 1.0,
             nodeMetric = NONE,
             nodeSepPt = 10.0,
             ringSepPt = 24.0,
             innerRadiusPt = 20.0,
             outerRadiusPt = 80.0,
             chordRadiusPt = 60.0,
             chordThicknessPt = 10.0,
             chordGapDeg = 4.0,
             proportionalSectors = true,
             arcHeightRatio = 0.5,
             cellSizePt = 16.0,
             axisAnglesDeg = [~90.0, 30.0, 150.0],
             focusRings = 3,
             defaultNodeSize = {width = 14.0, height = 14.0},
             nodeSize = fn _ => {width = 14.0, height = 14.0},
             limits = GraphVizLimits.defaultLimits
           }
           val rIn = layoutWithResult (mkOpts OrderInput) g
           val rRcm = layoutWithResult (mkOpts OrderRcm) g
           fun drawMatrix (xOff, title, res : result, col) =
             let
               val gridBox = {minX = xOff, minY = 28.0, maxX = xOff + 128.0, maxY = 156.0}
               val bg = Draw.FillAndStroke {
                 contours = DrawPath.rect gridBox, rule = Draw.NonZero,
                 fill = Draw.Solid (Color.fromRgb8 (248, 250, 253)),
                 style = {widthPt = 0.8, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [], dashOffset = 0.0},
                 stroke = Draw.Solid (Color.fromRgb8 (190, 200, 215))
               }
               val cells = List.map (fn (mc : matrix_cell) =>
                 let
                   val b0 = #box mc
                   val b = {minX = #minX b0 + xOff, minY = #minY b0 + 28.0, maxX = #maxX b0 + xOff, maxY = #maxY b0 + 28.0}
                 in
                   Draw.Fill {
                     contours = DrawPath.roundedRect (b, 2.0, 2.0),
                     rule = Draw.NonZero,
                     paint = Draw.Solid col
                   }
                 end) (#matrixCells res)
               val p = FontLayout.layoutParagraph {
                 book = book, typeface = FontBook.latinModernPair, sizePt = 8.8, maxWidthPt = NONE,
                 lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
               } title
               val lbl = Draw.Paragraph {origin = Geom2d.pt (xOff + 64.0 - 0.5 * #widthPt p, 8.0), paragraph = p, paint = Draw.Solid Color.black}
             in
               Draw.Group (lbl :: bg :: cells)
             end
         in
           {
             widthPt = 336.0,
             heightPt = 172.0,
             background = SOME Color.white,
             root = Draw.Group [
               drawMatrix (24.0, "OrderInput (Scattered)", rIn, Color.fromRgb8 (145, 160, 180)),
               drawMatrix (184.0, "OrderRcm (Banded)", rRcm, Color.fromRgb8 (40, 110, 175))
             ]
           }
         end

     Example: `#mode defaultMatrixOptions = AdjMatrix andalso (case #nodeOrder defaultMatrixOptions of OrderRcm => true | _ => false)` *)
  val defaultMatrixOptions : options

  (* Default `FocusConcentric` options ordered by descending PageRank centrality.

     Example: `#mode defaultFocusOptions = FocusConcentric andalso #focusMode defaultFocusOptions = FocusPageRank` *)
  val defaultFocusOptions : options

  (* `layout opts g` computes a 2D relational layout for `g`.

     Raises: `GraphError.GraphError` on invalid options, missing focus node, or exceeded limits.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]} val lay = layout defaultArcOptions g in Vector.length (#nodes lay) = 3 andalso Vector.length (#edges lay) = 2 end` *)
  val layout : options -> ('n, 'e) Graph.t -> GraphGeom.layout

  (* `layoutWithResult opts g` computes the 2D relational layout together with seriation order, chord ribbons, matrix cells, and ring indices.

     Raises: `GraphError.GraphError` on invalid options, missing focus node, or exceeded limits.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ()), (0, 2, ())]} val r = layoutWithResult defaultChordOptions g in List.length (#chordSectors r) = 3 andalso List.length (#chordRibbons r) = 3 end` *)
  val layoutWithResult : options -> ('n, 'e) Graph.t -> result

  (* `seriate ord g` computes the vertex seriation order for `g` under strategy `ord`.

     Raises: `GraphError.GraphError` if `g` exceeds limits or weights are invalid.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2, 3], edges = [(0, 1, ()), (1, 2, ()), (2, 3, ())]} in List.length (seriate OrderRcm g) = 4 end` *)
  val seriate : node_order -> ('n, 'e) Graph.t -> Graph.node_id list
end
