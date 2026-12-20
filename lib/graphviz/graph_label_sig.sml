(* Conflict-free label placement for internal/external node labels (including
   LaTeX math and DrawTable records), port labels, edge midpoint/head/tail/curved
   labels, and greedy/LabelAdjust/annealing overlap elimination.

   Area: Graphics *)
signature GRAPH_LABEL =
sig
  (* ---- Types ---- *)

  (* Placement preference for external node labels around a node boundary. *)
  datatype node_label_mode =
      NodeLabelInternal                         (* Center label inside the node box. *)
    | NodeLabelExternal of GraphPort.compass option (* Place outside the node at preferred compass or auto slot. *)

  (* Anchor strategy along an edge for edge labels. *)
  datatype edge_label_pos =
      EdgeLabelMidpoint (* Place near edge arc-length midpoint (`t = 0.5`). *)
    | EdgeLabelHead     (* Place near target head (`t = 0.82`). *)
    | EdgeLabelTail     (* Place near source tail (`t = 0.18`). *)
    | EdgeLabelExternal (* Place with radial offset away from edge corridor. *)
    | EdgeLabelCurved   (* Follow the edge curve via `followPath` and `DrawTextPath`. *)

  (* Conflict-resolution algorithm eliminating label-label and label-node overlaps.

     Figure (labels): Conflict-free node, port, midpoint, and curved edge labels with LaTeX math and label halos.

         let
           val book = FontBook.default ()
           val tf = FontBook.latinModernPair
           val g = Graph.fromEdges Graph.Directed {
             nodes = [0, 1, 2, 3],
             edges = [(0, 1, ()), (1, 2, ()), (0, 3, ()), (2, 3, ())]
           }
           fun mkNode (id, cx, cy, w, h, shp) : GraphGeom.node_geom = {
             node = id,
             box = {minX = cx - 0.5 * w, minY = cy - 0.5 * h, maxX = cx + 0.5 * w, maxY = cy + 0.5 * h},
             center = Geom2d.pt (cx, cy),
             shape = shp
           }
           val lay0 = GraphGeom.makeLayout {
             nodes = Vector.fromList [
               mkNode (0, 62.0, 58.0, 62.0, 28.0, GraphShape.RoundedBox),
               mkNode (1, 200.0, 42.0, 58.0, 28.0, GraphShape.RoundedBox),
               mkNode (2, 336.0, 58.0, 62.0, 28.0, GraphShape.RoundedBox),
               mkNode (3, 200.0, 152.0, 54.0, 28.0, GraphShape.Diamond)
             ],
             ports = Vector.fromList [
               {node = 0, port = "out", side = GraphPort.PortEast, pos = Geom2d.pt (93.0, 58.0)},
               {node = 2, port = "in", side = GraphPort.PortWest, pos = Geom2d.pt (305.0, 58.0)}
             ],
             clusters = Vector.fromList [],
             edges = Vector.fromList [],
             labels = Vector.fromList []
           }
           val rOpts = GraphRoute.withMode GraphRoute.RouteCurved GraphRoute.defaultOptions
           val routed = GraphRoute.routeEdges rOpts (g, lay0)
           val lOpts : options = {
             solver = LabelGreedyProfit,
             book = book,
             typeface = tf,
             nodeFontSizePt = 9.0,
             edgeFontSizePt = 8.0,
             portFontSizePt = 7.0,
             clusterFontSizePt = 9.0,
             paddingPt = 4.0,
             edgeOffsetPt = 7.0,
             portOffsetPt = 5.0,
             maxWidthPt = NONE,
             seed = 0w17,
             maxIterations = 120,
             nodeLabel = fn 0 => SOME {text = "$S_0$", mode = NodeLabelInternal}
                          | 1 => SOME {text = "$H_1(x)$", mode = NodeLabelInternal}
                          | 2 => SOME {text = "$T_2$", mode = NodeLabelInternal}
                          | 3 => SOME {text = "Sink", mode = NodeLabelExternal (SOME GraphPort.CompassS)}
                          | _ => NONE,
             edgeLabel = fn 0 => SOME {text = "curved flow", pos = EdgeLabelCurved}
                          | 1 => SOME {text = "$w_{12}$", pos = EdgeLabelMidpoint}
                          | 2 => SOME {text = "tail", pos = EdgeLabelTail}
                          | 3 => SOME {text = "head", pos = EdgeLabelHead}
                          | _ => NONE,
             portLabel = fn (0, "out") => SOME "out"
                          | (2, "in") => SOME "in"
                          | _ => NONE,
             clusterLabel = fn _ => NONE,
             limits = GraphVizLimits.defaultLimits
           }
           val labeled = placeLabels lOpts (g, routed)
           val eSty = {widthPt = 1.3, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
           val nSty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
           val edgeNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
             Draw.Stroke {contours = [#segments eg], style = eSty, paint = Draw.Solid (Color.fromRgb8 (65, 100, 145))} :: acc) [] (#edges labeled)
           val nodeNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
             GraphShape.render {
               shape = #shape ng, box = #box ng,
               fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
               stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
               strokeStyle = nSty
             } :: acc) [] (#nodes labeled)
           val portNodes = Vector.foldr (fn (pg : GraphGeom.port_geom, acc) =>
             Draw.Fill {contours = DrawPath.circle (#pos pg, 2.5), rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (190, 75, 45))} :: acc) [] (#ports labeled)
           val lblNodes = Vector.foldr (fn (lg : GraphGeom.label_geom, acc) =>
             let
               val (sz, halo) =
                 case #owner lg of
                   GraphGeom.LabelNode _ => (9.0, NONE)
                 | GraphGeom.LabelPort _ => (7.0, SOME Color.white)
                 | _ => (8.0, SOME Color.white)
             in
               renderLabel {
                 book = book, typeface = tf, fontSizePt = sz,
                 paint = Draw.Solid Color.black, haloColor = halo, haloWidthPt = 1.5, label = lg
               } :: acc
             end) [] (#labels labeled)
         in
           {
             widthPt = 396.0,
             heightPt = 205.0,
             background = SOME Color.white,
             root = Draw.Group (edgeNodes @ nodeNodes @ portNodes @ lblNodes)
           }
         end *)
  datatype solver =
      LabelGreedyProfit (* yFiles-style discrete candidate profit-based overlap minimization. *)
    | LabelAdjust       (* Gephi `LabelAdjust` iterative R-tree overlap repulsion. *)
    | LabelAnnealing    (* Simulated-annealing candidate and nudge placement solver. *)

  (* Node label text and internal/external placement specification. *)
  type node_label_spec = {
    text : string,
    mode : node_label_mode
  }

  (* Edge label text and anchor/curve placement specification. *)
  type edge_label_spec = {
    text : string,
    pos : edge_label_pos
  }

  (* Complete configuration record for `GraphLabel` placement and overlap elimination. *)
  type options = {
    solver : solver,
    book : FontBook.t,
    typeface : FontBook.typeface_pair,
    nodeFontSizePt : real,
    edgeFontSizePt : real,
    portFontSizePt : real,
    clusterFontSizePt : real,
    paddingPt : real,
    edgeOffsetPt : real,
    portOffsetPt : real,
    maxWidthPt : real option,
    seed : Word64.word,
    maxIterations : int,
    nodeLabel : Graph.node_id -> node_label_spec option,
    edgeLabel : Graph.edge_id -> edge_label_spec option,
    portLabel : Graph.node_id * GraphPort.port_id -> string option,
    clusterLabel : GraphHierarchy.cluster_id -> string option,
    limits : GraphVizLimits.limits
  }

  (* Detailed label placement result reporting counts and residual overlaps. *)
  type result = {
    layout : GraphGeom.layout,
    placedCount : int,
    overlapCount : int,
    movedCount : int
  }

  (* ---- Defaults ---- *)

  (* `defaultOptions book` constructs default `GraphLabel` options using `LabelGreedyProfit` and `book`.

     Example: `#solver (defaultOptions (FontBook.default ())) = LabelGreedyProfit` *)
  val defaultOptions : FontBook.t -> options

  (* `withSolver s opts` returns `opts` with `#solver` set to `s`.

     Example: `#solver (withSolver LabelAdjust (defaultOptions (FontBook.default ()))) = LabelAdjust` *)
  val withSolver : solver -> options -> options

  (* ---- Measurement, placement, and rendering ---- *)

  (* `measureText cfg text` measures prose and inline LaTeX `$...$` `text` via `FontLayout.layoutMixedMath`.

     Example: `let val sz = measureText {book = FontBook.default (), typeface = FontBook.latinModernPair, fontSizePt = 10.0, maxWidthPt = NONE} "$x^2 + y$" in #width sz > 0.0 andalso #height sz > 0.0 end` *)
  val measureText : {
    book : FontBook.t,
    typeface : FontBook.typeface_pair,
    fontSizePt : real,
    maxWidthPt : real option
  } -> string -> Geom2d.size

  (* `placeLabels opts (g, lay)` places node, port, cluster, and edge labels onto `lay` without modifying nodes or edges.

     Raises: `GraphError.GraphError` on invalid options or exceeded limits.

     Example: `let val book = FontBook.default () val g = Graph.fromEdges Graph.Directed {nodes = [0, 1], edges = [(0, 1, ())]} val lay0 = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 40.0, maxY = 20.0}, center = Geom2d.pt (20.0, 10.0), shape = GraphShape.Box}, {node = 1, box = {minX = 120.0, minY = 0.0, maxX = 160.0, maxY = 20.0}, center = Geom2d.pt (140.0, 10.0), shape = GraphShape.Box}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [{edge = 0, segments = [Geom2d.SegLine (Geom2d.pt (40.0, 10.0), Geom2d.pt (120.0, 10.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}], labels = Vector.fromList []} val opts = {solver = #solver (defaultOptions book), book = book, typeface = #typeface (defaultOptions book), nodeFontSizePt = 10.0, edgeFontSizePt = 9.0, portFontSizePt = 8.0, clusterFontSizePt = 10.0, paddingPt = 3.0, edgeOffsetPt = 6.0, portOffsetPt = 4.0, maxWidthPt = NONE, seed = 0w1, maxIterations = 80, nodeLabel = fn u => SOME {text = Int.toString u, mode = NodeLabelInternal}, edgeLabel = fn _ => SOME {text = "e0", pos = EdgeLabelMidpoint}, portLabel = fn _ => NONE, clusterLabel = fn _ => NONE, limits = GraphVizLimits.defaultLimits} val lay1 = placeLabels opts (g, lay0) in Vector.length (#labels lay1) = 3 andalso LayoutMetrics.labelOverlaps lay1 = 0 end` *)
  val placeLabels : options -> ('n, 'e) Graph.t * GraphGeom.layout -> GraphGeom.layout

  (* `placeLabelsWithResult opts (g, lay)` places labels and reports placed, overlap, and moved label counts.

     Raises: `GraphError.GraphError` on invalid options or exceeded limits.

     Example: `let val book = FontBook.default () val g = Graph.fromEdges Graph.Undirected {nodes = [0], edges = []} val lay0 = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 30.0, maxY = 20.0}, center = Geom2d.pt (15.0, 10.0), shape = GraphShape.Box}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val r = placeLabelsWithResult (defaultOptions book) (g, lay0) in #overlapCount r = 0 end` *)
  val placeLabelsWithResult : options -> ('n, 'e) Graph.t * GraphGeom.layout -> result

  (* `resolveOverlaps opts lay` runs the configured overlap elimination solver on existing `#labels lay`.

     Raises: `GraphError.GraphError` on invalid options.

     Figure: Before and after `LabelAdjust` overlap elimination on colliding edge and external node labels.

         let
           val book = FontBook.default ()
           val tf = FontBook.latinModernPair
           fun mkLbl (owner, txt, x0, y0, w, h) : GraphGeom.label_geom = {
             owner = owner, text = txt,
             box = {minX = x0, minY = y0, maxX = x0 + w, maxY = y0 + h},
             anchor = Geom2d.pt (x0 + 0.5 * w, y0 + 0.5 * h),
             angleRad = 0.0, followPath = NONE
           }
           val lay0 = GraphGeom.makeLayout {
             nodes = Vector.fromList [
               {node = 0, box = {minX = 56.0, minY = 48.0, maxX = 114.0, maxY = 74.0}, center = Geom2d.pt (85.0, 61.0), shape = GraphShape.RoundedBox}
             ],
             ports = Vector.fromList [], clusters = Vector.fromList [],
             edges = Vector.fromList [],
             labels = Vector.fromList [
               mkLbl (GraphGeom.LabelEdge 0, "alpha", 64.0, 52.0, 34.0, 14.0),
               mkLbl (GraphGeom.LabelEdge 1, "beta", 72.0, 58.0, 32.0, 14.0),
               mkLbl (GraphGeom.LabelEdge 2, "gamma", 58.0, 62.0, 38.0, 14.0),
               mkLbl (GraphGeom.LabelEdge 3, "delta", 82.0, 50.0, 32.0, 14.0)
             ]
           }
           val lay1 = resolveOverlaps (withSolver LabelAdjust (defaultOptions book)) lay0
           fun drawOne (xOff, title, lay : GraphGeom.layout, boxCol) =
             let
               val shifted = GraphGeom.translateLayout (xOff, 20.0) lay
               val nSty = {widthPt = 1.0, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
               val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
                 GraphShape.render {
                   shape = #shape ng, box = #box ng,
                   fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
                   stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
                   strokeStyle = nSty
                 } :: acc) [] (#nodes shifted)
               val ls = Vector.foldr (fn (lg : GraphGeom.label_geom, acc) =>
                 let
                   val bg = Draw.FillAndStroke {
                     contours = DrawPath.roundedRect (#box lg, 2.0, 2.0),
                     rule = Draw.NonZero,
                     fill = Draw.Solid (Color.withAlpha 0.35 boxCol),
                     style = {widthPt = 0.7, cap = DrawPath.CapButt, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
                     stroke = Draw.Solid boxCol
                   }
                   val nd = renderLabel {
                     book = book, typeface = tf, fontSizePt = 8.5,
                     paint = Draw.Solid Color.black, haloColor = SOME Color.white, haloWidthPt = 1.0, label = lg
                   }
                 in
                   bg :: nd :: acc
                 end) [] (#labels shifted)
               val p = FontLayout.layoutParagraph {
                 book = book, typeface = tf, sizePt = 8.8, maxWidthPt = NONE,
                 lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
               } title
               val hdr = Draw.Paragraph {origin = Geom2d.pt (xOff + 85.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
             in
               Draw.Group (hdr :: (ns @ ls))
             end
         in
           {
             widthPt = 396.0,
             heightPt = 148.0,
             background = SOME Color.white,
             root = Draw.Group [
               drawOne (12.0, "Colliding Input Labels", lay0, Color.fromRgb8 (205, 75, 55)),
               drawOne (208.0, "After LabelAdjust", lay1, Color.fromRgb8 (45, 140, 85))
             ]
           }
         end

     Example: `let val book = FontBook.default () val l0 : GraphGeom.label_geom = {owner = GraphGeom.LabelEdge 0, text = "a", box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 12.0}, anchor = Geom2d.pt (10.0, 6.0), angleRad = 0.0, followPath = NONE} val l1 : GraphGeom.label_geom = {owner = GraphGeom.LabelEdge 1, text = "b", box = {minX = 4.0, minY = 2.0, maxX = 24.0, maxY = 14.0}, anchor = Geom2d.pt (14.0, 8.0), angleRad = 0.0, followPath = NONE} val lay0 = GraphGeom.makeLayout {nodes = Vector.fromList [], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList [l0, l1]} val lay1 = resolveOverlaps (withSolver LabelAdjust (defaultOptions book)) lay0 in LayoutMetrics.labelOverlaps lay1 = 0 end` *)
  val resolveOverlaps : options -> GraphGeom.layout -> GraphGeom.layout

  (* `renderLabel cfg` renders a `GraphGeom.label_geom` to a `Draw.node`, using `DrawTextPath` when `followPath` is set and optional `Draw.labelHalo`.

     Example: `let val book = FontBook.default () val lg : GraphGeom.label_geom = {owner = GraphGeom.LabelNode 0, text = "$x_0$", box = {minX = 0.0, minY = 0.0, maxX = 24.0, maxY = 12.0}, anchor = Geom2d.pt (12.0, 6.0), angleRad = 0.0, followPath = NONE} val nd = renderLabel {book = book, typeface = FontBook.latinModernPair, fontSizePt = 10.0, paint = Draw.Solid Color.black, haloColor = SOME Color.white, haloWidthPt = 1.5, label = lg} in case Draw.bounds nd of Geom2d.Box _ => true | Geom2d.EmptyBox => false end` *)
  val renderLabel : {
    book : FontBook.t,
    typeface : FontBook.typeface_pair,
    fontSizePt : real,
    paint : Draw.paint,
    haloColor : Color.t option,
    haloWidthPt : real,
    label : GraphGeom.label_geom
  } -> Draw.node
end
