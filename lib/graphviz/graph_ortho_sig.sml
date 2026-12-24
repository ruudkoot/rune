(* Orthogonal, planar straight-line, upward planar, visibility, series-parallel,
   and octilinear metro-map graph layout engines.

   Area: Graphics *)
signature GRAPH_ORTHO =
sig
  (* ---- Configuration types ---- *)

  (* Orthogonal, planar straight-line, visibility, series-parallel, or metro algorithm. *)
  datatype algorithm =
      OrthoTamassia    (* OGDF planarization plus Tamassia min-cost-flow orthogonalization. *)
    | OrthoKandinsky   (* Arbitrary-degree Kandinsky cage/grid min-cost-flow orthogonalization. *)
    | StraightSchnyder (* Schnyder grid wood straight-line drawing for planar graphs. *)
    | StraightFpp      (* Fraysseix-Pach-Pollack canonical-ordering straight-line grid drawing. *)
    | StraightTutte    (* Tutte barycentric convex-polygon drawing via `SparseKrylov.cg`. *)
    | UpwardPlanar     (* Upward planar drawing for planar st-DAGs. *)
    | VisibilityRep    (* Tamassia-Tollis horizontal-bar and vertical-segment visibility layout. *)
    | SeriesParallel   (* Recursive SP-tree layout via GraphStruct.seriesParallel. *)
    | OctilinearMetro  (* Schematic 45-degree-multiple octilinear metro-map layout. *)

  (* Compaction solver applied after orthogonalization. *)
  datatype compactor =
      CompactFlow (* Minimum-length 1D compaction via GraphFlow.networkSimplex. *)
    | CompactVpsc (* Minimum quadratic deviation compaction via Geom2dMesh.vpscSolve. *)

  (* Configuration record for orthogonal, planar, and schematic graph layout. *)
  type options = {
    algorithm : algorithm,
    compactor : compactor,
    gridStepPt : real,
    nodesepPt : real,
    ranksepPt : real,
    defaultNodeSize : Geom2d.size,
    defaultNodeShape : GraphShape.t,
    nodeSize : Graph.node_id -> Geom2d.size,
    nodeShape : Graph.node_id -> GraphShape.t,
    initialPos : (Graph.node_id -> Geom2d.point) option,
    limits : GraphVizLimits.limits
  }

  (* Detailed layout result reporting planarization crossings, bends, and components.

     Figure: Comparison of Tamassia orthogonal, Schnyder straight-line, Tamassia-Tollis visibility, and octilinear metro layouts.

         let
           val book = FontBook.default ()
           val tf = FontBook.latinModernPair
           val k4 = Graph.fromEdges Graph.Undirected {
             nodes = [0, 1, 2, 3],
             edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ()), (0, 2, ()), (1, 3, ())]
           }
           val st = Graph.fromEdges Graph.Undirected {
             nodes = [0, 1, 2, 3, 4],
             edges = [(0, 1, ()), (1, 2, ()), (2, 0, ()), (0, 3, ()), (1, 3, ()), (2, 3, ()), (0, 4, ()), (1, 4, ()), (3, 4, ())]
           }
           val gVis = Graph.fromEdges Graph.Directed {
             nodes = [0, 1, 2, 3],
             edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (2, 3, ()), (0, 3, ())]
           }
           val gMetro = Graph.fromEdges Graph.Undirected {
             nodes = [0, 1, 2, 3, 4, 5],
             edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 4, ()), (4, 5, ()), (1, 4, ()), (0, 3, ())]
           }
           val baseOpts = {
             algorithm = OrthoTamassia,
             compactor = CompactFlow,
             gridStepPt = 18.0,
             nodesepPt = 14.0,
             ranksepPt = 20.0,
             defaultNodeSize = {width = 14.0, height = 14.0},
             defaultNodeShape = GraphShape.RoundedBox,
             nodeSize = fn _ => {width = 14.0, height = 14.0},
             nodeShape = fn _ => GraphShape.RoundedBox,
             initialPos = NONE,
             limits = GraphVizLimits.defaultLimits
           }
           val l1 = layout (withAlgorithm OrthoTamassia baseOpts) k4
           val l2 = layout (withAlgorithm StraightSchnyder baseOpts) st
           val l3 = layout (withAlgorithm VisibilityRep baseOpts) gVis
           val l4 = layout (withAlgorithm OctilinearMetro baseOpts) gMetro
           val panelW = 195.0
           val panelH = 145.0
           val gap = 12.0
           val w = 2.0 * panelW + 3.0 * gap
           val h = 2.0 * panelH + 3.0 * gap
           fun drawPanel (col, row, title, lay : GraphGeom.layout, edgeCol) =
             let
               val px = gap + Real.fromInt col * (panelW + gap)
               val py = gap + Real.fromInt row * (panelH + gap)
               val frame = Draw.FillAndStroke {
                 contours = DrawPath.roundedRect ({minX = px, minY = py, maxX = px + panelW, maxY = py + panelH}, 4.0, 4.0),
                 rule = Draw.NonZero,
                 fill = Draw.Solid (Color.fromRgb8 (250, 251, 253)),
                 style = {widthPt = 0.8, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
                 stroke = Draw.Solid (Color.fromRgb8 (200, 210, 224))
               }
               val para = FontLayout.layoutParagraph {
                 book = book, typeface = tf, sizePt = 8.5, maxWidthPt = NONE,
                 lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
               } title
               val titleN = Draw.Paragraph {origin = Geom2d.pt (px + 8.0, py + 6.0), paragraph = para, paint = Draw.Solid Color.black}
               val innerBox = {minX = px + 10.0, minY = py + 22.0, maxX = px + panelW - 10.0, maxY = py + panelH - 8.0}
               val fitted = GraphGeom.fitToBox (innerBox, {marginPt = 4.0, preserveAspect = true}) lay
               val eSty = {widthPt = 1.3, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
               val nSty = {widthPt = 1.0, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
               val eNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
                 Draw.Stroke {contours = [#segments eg], style = eSty, paint = Draw.Solid edgeCol} :: acc) [] (#edges fitted)
               val nNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
                 GraphShape.render {
                   shape = #shape ng, box = #box ng,
                   fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
                   stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
                   strokeStyle = nSty
                 } :: acc) [] (#nodes fitted)
             in
               Draw.Group (frame :: titleN :: (eNodes @ nNodes))
             end
         in
           {
             widthPt = w,
             heightPt = h,
             background = SOME Color.white,
             root = Draw.Group [
               drawPanel (0, 0, "Tamassia Orthogonal (K4)", l1, Color.fromRgb8 (55, 95, 150)),
               drawPanel (1, 0, "Schnyder Straight-Line", l2, Color.fromRgb8 (45, 130, 95)),
               drawPanel (0, 1, "Tamassia-Tollis Visibility", l3, Color.fromRgb8 (145, 75, 55)),
               drawPanel (1, 1, "Octilinear Metro-Map", l4, Color.fromRgb8 (125, 65, 155))
             ]
           }
         end *)
  type result = {
    layout : GraphGeom.layout,
    crossingDummyNodes : Graph.node_id list,
    crossingPoints : Geom2d.point list,
    crossingCount : int,
    bendCount : int,
    componentCount : int,
    usedPlanar : bool
  }

  (* ---- Defaults and modifiers ---- *)

  (* Default options using `OrthoTamassia` and `CompactFlow`.

     Example: `#algorithm defaultOptions = OrthoTamassia andalso #compactor defaultOptions = CompactFlow` *)
  val defaultOptions : options

  (* `withAlgorithm alg opts` returns `opts` with `#algorithm` set to `alg`.

     Example: `#algorithm (withAlgorithm OctilinearMetro defaultOptions) = OctilinearMetro` *)
  val withAlgorithm : algorithm -> options -> options

  (* `withCompactor cmp opts` returns `opts` with `#compactor` set to `cmp`.

     Example: `#compactor (withCompactor CompactVpsc defaultOptions) = CompactVpsc` *)
  val withCompactor : compactor -> options -> options

  (* ---- Layout entry points ---- *)

  (* `layout opts g` computes a 2D orthogonal, planar, visibility, or metro layout for `g`.

     Raises: `GraphError.GraphError` on invalid options, `NotDag` for cyclic input under `UpwardPlanar`, or exceeded limits.

     Figure: Side-by-side comparison of Kandinsky orthogonal (`OrthoKandinsky`) and Tutte barycentric (`StraightTutte`) layouts.

         let
           val book = FontBook.default ()
           val gHub = Graph.fromEdges Graph.Undirected {
             nodes = [0, 1, 2, 3, 4, 5, 6],
             edges = [(0, 1, ()), (0, 2, ()), (0, 3, ()), (0, 4, ()), (0, 5, ()), (0, 6, ()), (1, 2, ()), (3, 4, ()), (5, 6, ())]
           }
           val gPlanar = Graph.fromEdges Graph.Undirected {
             nodes = [0, 1, 2, 3, 4, 5],
             edges = [(0, 1, ()), (1, 2, ()), (2, 0, ()), (0, 3, ()), (1, 3, ()), (1, 4, ()), (2, 4, ()), (2, 5, ()), (0, 5, ()), (3, 4, ()), (4, 5, ()), (5, 3, ())]
           }
           val lKand = layout (withAlgorithm OrthoKandinsky defaultOptions) gHub
           val lTutte = layout (withAlgorithm StraightTutte defaultOptions) gPlanar
           fun drawPanel (px, title, lay0 : GraphGeom.layout, edgeCol) =
             let
               val lay = GraphGeom.fitToBox ({minX = px, minY = 26.0, maxX = px + 184.0, maxY = 178.0}, {marginPt = 8.0, preserveAspect = true}) lay0
               val eSty = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
               val nSty = {widthPt = 1.0, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
               val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
                 Draw.Stroke {contours = [#segments eg], style = eSty, paint = Draw.Solid edgeCol} :: acc) [] (#edges lay)
               val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
                 GraphShape.render {
                   shape = GraphShape.RoundedBox, box = #box ng,
                   fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
                   stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
                   strokeStyle = nSty
                 } :: acc) [] (#nodes lay)
               val p = FontLayout.layoutParagraph {
                 book = book, typeface = FontBook.latinModernPair, sizePt = 8.8, maxWidthPt = NONE,
                 lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
               } title
               val lbl = Draw.Paragraph {origin = Geom2d.pt (px + 92.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
             in
               Draw.Group (lbl :: (es @ ns))
             end
         in
           {
             widthPt = 398.0,
             heightPt = 188.0,
             background = SOME Color.white,
             root = Draw.Group [
               drawPanel (10.0, "Kandinsky Orthogonal (Hub)", lKand, Color.fromRgb8 (50, 95, 155)),
               drawPanel (204.0, "Tutte Barycentric Planar", lTutte, Color.fromRgb8 (45, 130, 95))
             ]
           }
         end

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2, 3], edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ())]} val lay = layout defaultOptions g in Vector.length (#nodes lay) = 4 andalso isStrictlyOrthogonal lay end` *)
  val layout : options -> ('n, 'e) Graph.t -> GraphGeom.layout

  (* `layoutWithResult opts g` computes the 2D layout and reports crossings, bends, and component count.

     Raises: `GraphError.GraphError` on invalid options, `NotDag` for cyclic input under `UpwardPlanar`, or exceeded limits.

     Example: `let val k5 = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2, 3, 4], edges = [(0, 1, ()), (0, 2, ()), (0, 3, ()), (0, 4, ()), (1, 2, ()), (1, 3, ()), (1, 4, ()), (2, 3, ()), (2, 4, ()), (3, 4, ())]} val r = layoutWithResult defaultOptions k5 in #crossingCount r = 1 andalso isStrictlyOrthogonal (#layout r) end` *)
  val layoutWithResult : options -> ('n, 'e) Graph.t -> result

  (* ---- Geometric validators ---- *)

  (* `isStrictlyOrthogonal lay` returns `true` iff every edge segment in `lay` is strictly horizontal or vertical.

     Example: `isStrictlyOrthogonal GraphGeom.emptyLayout` *)
  val isStrictlyOrthogonal : GraphGeom.layout -> bool

  (* `isStrictlyOctilinear lay` returns `true` iff every edge segment in `lay` lies on a 45-degree multiple.

     Figure: Series-parallel SP-tree decomposition (`SeriesParallel`) beside an octilinear schematic transit network (`OctilinearMetro`).

         let
           val book = FontBook.default ()
           val gSp = Graph.fromEdges Graph.Directed {
             nodes = [0, 1, 2, 3, 4, 5],
             edges = [(0, 1, ()), (1, 3, ()), (0, 2, ()), (2, 3, ()), (3, 4, ()), (3, 5, ()), (4, 5, ())]
           }
           val gMetro = Graph.fromEdges Graph.Undirected {
             nodes = [0, 1, 2, 3, 4, 5, 6, 7],
             edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (4, 2, ()), (2, 5, ()), (5, 6, ()), (1, 7, ()), (7, 5, ())]
           }
           val lSp = layout (withAlgorithm SeriesParallel defaultOptions) gSp
           val lMet = layout (withAlgorithm OctilinearMetro defaultOptions) gMetro
           fun drawOne (px, title, lay0 : GraphGeom.layout, col) =
             let
               val lay = GraphGeom.fitToBox ({minX = px, minY = 26.0, maxX = px + 184.0, maxY = 172.0}, {marginPt = 8.0, preserveAspect = true}) lay0
               val eSty = {widthPt = 1.5, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
               val nSty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
               val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
                 Draw.Stroke {contours = [#segments eg], style = eSty, paint = Draw.Solid col} :: acc) [] (#edges lay)
               val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
                 GraphShape.render {
                   shape = GraphShape.Circle, box = #box ng,
                   fill = SOME (Draw.Solid Color.white),
                   stroke = SOME (Draw.Solid col),
                   strokeStyle = nSty
                 } :: acc) [] (#nodes lay)
               val p = FontLayout.layoutParagraph {
                 book = book, typeface = FontBook.latinModernPair, sizePt = 8.8, maxWidthPt = NONE,
                 lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
               } title
               val lbl = Draw.Paragraph {origin = Geom2d.pt (px + 92.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
             in
               Draw.Group (lbl :: (es @ ns))
             end
         in
           {
             widthPt = 398.0,
             heightPt = 182.0,
             background = SOME Color.white,
             root = Draw.Group [
               drawOne (10.0, "Series-Parallel SP-Tree", lSp, Color.fromRgb8 (45, 115, 175)),
               drawOne (204.0, "Octilinear Metro Schematic", lMet, Color.fromRgb8 (175, 70, 50))
             ]
           }
         end

     Example: `isStrictlyOctilinear GraphGeom.emptyLayout` *)
  val isStrictlyOctilinear : GraphGeom.layout -> bool
end
