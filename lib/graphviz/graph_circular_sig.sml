(* Circular graph layout engine: Baur-Brandes and circular-sifting crossing
   minimization for single cycles, plus circo-style biconnected block-cut
   ring placement.

   Area: Graphics *)
signature GRAPH_CIRCULAR =
sig
  (* ---- Types ---- *)

  (* Circular layout mode selection.

     Figure: Comparison of single-cycle sifting and circo biconnected block-cut circular layouts.

         let
           val book = FontBook.default ()
           val g1 = Graph.fromEdges Graph.Undirected {
             nodes = [0, 1, 2, 3, 4, 5],
             edges = [(0, 3, ()), (1, 4, ()), (2, 5, ()),
                      (0, 2, ()), (2, 4, ()), (4, 0, ())]
           }
           val g2 = Graph.fromEdges Graph.Undirected {
             nodes = [0, 1, 2, 3, 4, 5, 6, 7],
             edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ()),
                      (2, 4, ()), (4, 5, ()), (5, 2, ()),
                      (0, 6, ()), (6, 7, ()), (7, 0, ())]
           }
           fun renderOne (titleStr, g, modeVal, xOff) =
             let
               val opts : options = {
                 mode = modeVal,
                 orderMethod = OrderBaurBrandesSifting,
                 edgeRouting = RouteCurvedArc,
                 root = NONE,
                 nodeSepPt = 16.0,
                 blockSepPt = 28.0,
                 componentGapPt = 30.0,
                 minRadiusPt = 40.0,
                 startAngleDeg = ~90.0,
                 clockwise = true,
                 siftRounds = 4,
                 defaultNodeSize = {width = 18.0, height = 18.0},
                 defaultNodeShape = GraphShape.Circle,
                 nodeSize = fn _ => {width = 18.0, height = 18.0},
                 nodeShape = fn _ => GraphShape.Circle,
                 limits = GraphVizLimits.defaultLimits
               }
               val rawLay = layout opts g
               val lay = GraphGeom.fitToBox ({minX = xOff, minY = 26.0, maxX = xOff + 185.0, maxY = 190.0}, {marginPt = 10.0, preserveAspect = true}) rawLay
               val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
               val eNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
                 Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (76, 98, 132))} :: acc) [] (#edges lay)
               val nNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
                 GraphShape.render {
                   shape = #shape ng,
                   box = #box ng,
                   fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
                   stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
                   strokeStyle = sty
                 } :: acc) [] (#nodes lay)
               val para = FontLayout.layoutParagraph {
                 book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
                 lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
               } titleStr
               val lbl = Draw.Paragraph {
                 origin = Geom2d.pt (xOff + 0.5 * (185.0 - #widthPt para), 6.0),
                 paragraph = para,
                 paint = Draw.Solid Color.black
               }
             in
               Draw.Group (lbl :: eNodes @ nNodes)
             end
         in
           {
             widthPt = 400.0,
             heightPt = 200.0,
             background = SOME Color.white,
             root = Draw.Group [
               renderOne ("Single-Cycle (Baur-Brandes + Sifting)", g1, SingleCycle, 10.0),
               renderOne ("Biconnected BC-Tree (circo)", g2, BiconnectedCirco, 205.0)
             ]
           }
         end *)
  datatype circular_mode =
      SingleCycle      (* Place each connected component on one crossing-minimized circle. *)
    | BiconnectedCirco (* Decompose via `GraphTraverse.bcTree` and arrange block rings radially. *)
    | Auto             (* Use `BiconnectedCirco` when cut vertices exist, else `SingleCycle`. *)

  (* Vertex ordering heuristic around each circular ring. *)
  datatype order_method =
      OrderBaurBrandesSifting (* Baur-Brandes greedy circular placement followed by circular sifting. *)
    | OrderBaurBrandes        (* Baur-Brandes greedy two-ended placement only. *)
    | OrderSifting            (* Circular adjacent sifting from BFS/input order. *)
    | OrderRcm                (* Reverse Cuthill-McKee ordering via `SparseLinAlg.rcmOrder`. *)
    | OrderDegree             (* Descending vertex degree ordering. *)
    | OrderBfs                (* Breadth-first traversal ordering. *)
    | OrderInput              (* Ascending graph node identifier order. *)

  (* Edge routing style across circular chords and inter-block links.

     Figure: Comparison of `RouteStraight`, `RouteCurvedArc`, and `RouteRadialBundle` chord routing on an 8-node graph.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Undirected {
             nodes = [0, 1, 2, 3, 4, 5, 6, 7],
             edges = [
               (0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 4, ()),
               (4, 5, ()), (5, 6, ()), (6, 7, ()), (7, 0, ()),
               (0, 4, ()), (1, 5, ()), (2, 6, ()), (0, 3, ()), (4, 7, ())
             ]
           }
           fun renderRoute (titleStr, rMode, xOff, col) =
             let
               val opts : options = {
                 mode = SingleCycle,
                 orderMethod = OrderBaurBrandesSifting,
                 edgeRouting = rMode,
                 root = NONE,
                 nodeSepPt = 14.0,
                 blockSepPt = 24.0,
                 componentGapPt = 24.0,
                 minRadiusPt = 38.0,
                 startAngleDeg = ~90.0,
                 clockwise = true,
                 siftRounds = 4,
                 defaultNodeSize = {width = 14.0, height = 14.0},
                 defaultNodeShape = GraphShape.Circle,
                 nodeSize = fn _ => {width = 14.0, height = 14.0},
                 nodeShape = fn _ => GraphShape.Circle,
                 limits = GraphVizLimits.defaultLimits
               }
               val rawLay = layout opts g
               val lay = GraphGeom.fitToBox ({minX = xOff, minY = 26.0, maxX = xOff + 124.0, maxY = 152.0}, {marginPt = 8.0, preserveAspect = true}) rawLay
               val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
               val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
                 Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.withAlpha 0.78 col)} :: acc) [] (#edges lay)
               val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
                 GraphShape.render {
                   shape = GraphShape.Circle, box = #box ng,
                   fill = SOME (Draw.Solid Color.white), stroke = SOME (Draw.Solid col), strokeStyle = sty
                 } :: acc) [] (#nodes lay)
               val p = FontLayout.layoutParagraph {
                 book = book, typeface = FontBook.latinModernPair, sizePt = 8.5, maxWidthPt = NONE,
                 lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
               } titleStr
               val lbl = Draw.Paragraph {origin = Geom2d.pt (xOff + 62.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
             in
               Draw.Group (lbl :: (es @ ns))
             end
         in
           {
             widthPt = 400.0,
             heightPt = 162.0,
             background = SOME Color.white,
             root = Draw.Group [
               renderRoute ("RouteStraight", RouteStraight, 8.0, Color.fromRgb8 (45, 95, 160)),
               renderRoute ("RouteCurvedArc", RouteCurvedArc, 138.0, Color.fromRgb8 (40, 130, 85)),
               renderRoute ("RouteRadialBundle", RouteRadialBundle, 268.0, Color.fromRgb8 (155, 70, 120))
             ]
           }
         end *)
  datatype edge_routing =
      RouteStraight     (* Straight clipped chords between node boundaries. *)
    | RouteCurvedArc    (* Smooth inward-bowed quadratic arcs for intra-ring chords. *)
    | RouteRadialBundle (* Chords bundled gently toward their ring center. *)

  (* Configuration record controlling circular layout mode, ordering, and ring spacing. *)
  type options = {
    mode : circular_mode,
    orderMethod : order_method,
    edgeRouting : edge_routing,
    root : Graph.node_id option,
    nodeSepPt : real,
    blockSepPt : real,
    componentGapPt : real,
    minRadiusPt : real,
    startAngleDeg : real,
    clockwise : bool,
    siftRounds : int,
    defaultNodeSize : Geom2d.size,
    defaultNodeShape : GraphShape.t,
    nodeSize : Graph.node_id -> Geom2d.size,
    nodeShape : Graph.node_id -> GraphShape.t,
    limits : GraphVizLimits.limits
  }

  (* Detailed circular layout result including per-ring vertex orders, block count, and crossings. *)
  type result = {
    layout : GraphGeom.layout,
    rings : Graph.node_id list list,
    blockCount : int,
    componentCount : int,
    crossings : int
  }

  (* ---- Defaults and helpers ---- *)

  (* Default circular options (`Auto`, `OrderBaurBrandesSifting`, `RouteStraight`).

     Example: `#mode defaultOptions = Auto andalso #orderMethod defaultOptions = OrderBaurBrandesSifting` *)
  val defaultOptions : options

  (* Default single-cycle options enforcing `SingleCycle` with `OrderBaurBrandesSifting`.

     Example: `#mode defaultSingleCycleOptions = SingleCycle` *)
  val defaultSingleCycleOptions : options

  (* Default `circo`-style biconnected ring options using `BiconnectedCirco`.

     Example: `#mode defaultCircoOptions = BiconnectedCirco` *)
  val defaultCircoOptions : options

  (* ---- Layout entry points ---- *)

  (* `layout opts g` computes a 2D circular or biconnected ring layout for `g`.

     Raises: `GraphError.GraphError` on invalid options, missing `root`, or exceeded limits.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2, 3], edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ())]} val lay = layout defaultOptions g in Vector.length (#nodes lay) = 4 andalso Vector.length (#edges lay) = 4 end` *)
  val layout : options -> ('n, 'e) Graph.t -> GraphGeom.layout

  (* `layoutWithResult opts g` computes the 2D circular layout plus ring vertex orders, block count, and crossings.

     Raises: `GraphError.GraphError` on invalid options, missing `root`, or exceeded limits.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2, 3], edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ())]} val r = layoutWithResult defaultSingleCycleOptions g in #crossings r = 0 andalso List.length (#rings r) = 1 end` *)
  val layoutWithResult : options -> ('n, 'e) Graph.t -> result

  (* `circularCrossings (order, edges)` counts exact pairwise chord crossings for vertex order `order`.

     Example: `circularCrossings ([0, 1, 2, 3], [(0, 2), (1, 3)]) = 1 andalso circularCrossings ([0, 2, 1, 3], [(0, 2), (1, 3)]) = 0` *)
  val circularCrossings : Graph.node_id list * (Graph.node_id * Graph.node_id) list -> int
end
