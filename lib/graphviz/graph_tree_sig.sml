(* Iterative O(n) tree, dendrogram, radial (twopi), phylogenetic, balloon,
   and cactus layouts handling forests and cyclic graphs via spanning-tree
   extraction without call-stack recursion.

   Area: Graphics *)
signature GRAPH_TREE =
sig
  (* ---- Types ---- *)

  (* Tree layout family covering tidy trees, dendrograms, radial, phylograms, balloon, and cactus.

     Figure: Side-by-side comparison of Reingold-Tilford tidy, radial twopi, and balloon tree layouts.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Directed {
             nodes = [0, 1, 2, 3, 4, 5, 6, 7, 8],
             edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (1, 4, ()),
                      (2, 5, ()), (2, 6, ()), (5, 7, ()), (5, 8, ())]
           }
           fun renderMode (titleStr, modeVal, xOff) =
             let
               val opts : options = {
                 mode = modeVal,
                 orientation = TopDown,
                 edgeRouting = RouteStraight,
                 nonTreePolicy = SpanningBfs,
                 root = SOME 0,
                 compact = false,
                 alignLeaves = true,
                 siblingSepPt = 14.0,
                 subtreeSepPt = 18.0,
                 levelSepPt = 28.0,
                 ringSepPt = 34.0,
                 componentGapPt = 24.0,
                 startAngleDeg = ~90.0,
                 sweepDeg = 360.0,
                 defaultNodeSize = {width = 18.0, height = 14.0},
                 defaultNodeShape = GraphShape.Circle,
                 nodeSize = fn _ => {width = 18.0, height = 14.0},
                 nodeShape = fn _ => GraphShape.Circle,
                 edgeLength = fn _ => 1.0,
                 nodeHeight = fn _ => NONE,
                 limits = GraphVizLimits.defaultLimits
               }
               val rawLay = layout opts g
               val lay = GraphGeom.fitToBox ({minX = xOff, minY = 26.0, maxX = xOff + 145.0, maxY = 176.0}, {marginPt = 8.0, preserveAspect = true}) rawLay
               val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
               val eNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
                 Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (80, 102, 134))} :: acc) [] (#edges lay)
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
                 origin = Geom2d.pt (xOff + 0.5 * (145.0 - #widthPt para), 6.0),
                 paragraph = para,
                 paint = Draw.Solid Color.black
               }
             in
               Draw.Group (lbl :: eNodes @ nNodes)
             end
         in
           {
             widthPt = 470.0,
             heightPt = 190.0,
             background = SOME Color.white,
             root = Draw.Group [
               renderMode ("Tidy (Reingold-Tilford)", TidyReingoldTilford, 8.0),
               renderMode ("Radial (twopi)", RadialTwopi, 162.0),
               renderMode ("Balloon", Balloon, 316.0)
             ]
           }
         end *)
  datatype tree_mode =
      TidyReingoldTilford  (* Buchheim-Juenger-Leipert O(n) tidy tree with variable node sizes. *)
    | Dendrogram           (* Hierarchical dendrogram with aligned leaves and branch heights. *)
    | RadialTwopi          (* Graphviz twopi concentric distance shells with sector allocation. *)
    | RadialTidy           (* Size-aware radial Reingold-Tilford tree layout. *)
    | PhylogramRectangular (* Rectangular cladogram or phylogram with accumulated branch lengths. *)
    | PhylogramCircular    (* Circular phylogram with radial branches and concentric arcs. *)
    | Balloon              (* Subtree-enclosing tangent orbit balloon layout. *)
    | CactusGroup          (* Non-overlapping external-tangent circular cactus tree. *)

  (* Primary growth direction for rectangular tree and dendrogram layouts. *)
  datatype orientation =
      TopDown   (* Root at top (`minY`), children downward. *)
    | BottomUp  (* Root at bottom (`maxY`), children upward. *)
    | LeftRight (* Root at left (`minX`), children rightward. *)
    | RightLeft (* Root at right (`maxX`), children leftward. *)

  (* Edge geometry style emitted for tree and non-tree edges. *)
  datatype edge_routing =
      RouteStraight        (* Straight clipped segments between parent and child boundaries. *)
    | RouteOrthogonalElbow (* Axis-aligned elbow connectors typical of dendrograms and phylograms. *)
    | RouteCurved          (* Smooth cubic Bezier tree branches along the primary growth axis. *)
    | RouteRadialArc       (* Radial spokes paired with concentric circular arcs where applicable. *)

  (* Policy when the input graph contains cycles or multi-parent DAG edges. *)
  datatype non_tree_policy =
      SpanningBfs (* Extract a breadth-first spanning forest and route non-tree chords directly. *)
    | SpanningDfs (* Extract a depth-first spanning forest and route non-tree chords directly. *)
    | StrictTree  (* Require an acyclic tree/forest and raise `InvalidArgument` on cycles. *)

  (* Configuration record controlling tree layout algorithm, spacing, and sizing. *)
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
    defaultNodeSize : Geom2d.size,
    defaultNodeShape : GraphShape.t,
    nodeSize : Graph.node_id -> Geom2d.size,
    nodeShape : Graph.node_id -> GraphShape.t,
    edgeLength : Graph.edge_id -> real,
    nodeHeight : Graph.node_id -> real option,
    limits : GraphVizLimits.limits
  }

  (* Detailed tree layout result including selected roots, spanning edges, and depth. *)
  type result = {
    layout : GraphGeom.layout,
    roots : Graph.node_id list,
    treeEdges : Graph.edge_id list,
    nonTreeEdges : Graph.edge_id list,
    maxDepth : int,
    componentCount : int
  }

  (* ---- Defaults ---- *)

  (* Default tidy tree options: `TidyReingoldTilford`, `TopDown`, `SpanningBfs`.

     Example: `#mode defaultOptions = TidyReingoldTilford andalso #orientation defaultOptions = TopDown` *)
  val defaultOptions : options

  (* Default dendrogram options with `Dendrogram`, `RouteOrthogonalElbow`, and `alignLeaves = true`.

     Figure: Hierarchical `Dendrogram` of a weighted merge tree with aligned leaves and orthogonal elbow connectors.

         let
           val book = FontBook.default ()
           val h = GraphHierarchy.fromDendrogram {
             leafCount = 6,
             merges = [
               {left = 0, right = 1, height = 1.0},
               {left = 2, right = 3, height = 1.6},
               {left = 4, right = 5, height = 2.2},
               {left = 6, right = 7, height = 3.2},
               {left = 9, right = 8, height = 4.6}
             ]
           }
           val rawLay = layoutHierarchy defaultDendrogramOptions h
           val lay = GraphGeom.fitToBox ({minX = 24.0, minY = 26.0, maxX = 336.0, maxY = 172.0}, {marginPt = 8.0, preserveAspect = true}) rawLay
           val sty = {widthPt = 1.3, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
           val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
             Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (65, 95, 140))} :: acc) [] (#edges lay)
           val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
             GraphShape.render {
               shape = GraphShape.Circle, box = #box ng,
               fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
               stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
               strokeStyle = sty
             } :: acc) [] (#nodes lay)
           val p = FontLayout.layoutParagraph {
             book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
             lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
             wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
           } "Hierarchical Dendrogram (Elbow Routing)"
           val lbl = Draw.Paragraph {origin = Geom2d.pt (180.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
         in
           {
             widthPt = 360.0,
             heightPt = 182.0,
             background = SOME Color.white,
             root = Draw.Group (lbl :: (es @ ns))
           }
         end

     Example: `#mode defaultDendrogramOptions = Dendrogram andalso #alignLeaves defaultDendrogramOptions` *)
  val defaultDendrogramOptions : options

  (* Default radial `twopi` options with full 360-degree sweep and concentric shells.

     Example: `#mode defaultRadialOptions = RadialTwopi andalso Real.== (#sweepDeg defaultRadialOptions, 360.0)` *)
  val defaultRadialOptions : options

  (* Default balloon tree options with circular nodes and straight clipped branches.

     Example: `#mode defaultBalloonOptions = Balloon` *)
  val defaultBalloonOptions : options

  (* Default cactus group tree options with non-overlapping tangent circular subtrees.

     Figure: Comparison of `PhylogramCircular` and `CactusGroup` external-tangent circular tree layouts.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Directed {
             nodes = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
             edges = [(0, 1, ()), (0, 2, ()), (0, 3, ()), (1, 4, ()), (1, 5, ()), (2, 6, ()), (2, 7, ()), (3, 8, ()), (3, 9, ())]
           }
           val phyloOpts : options = {
             mode = PhylogramCircular,
             orientation = TopDown,
             edgeRouting = RouteRadialArc,
             nonTreePolicy = SpanningBfs,
             root = SOME 0,
             compact = false,
             alignLeaves = true,
             siblingSepPt = 14.0,
             subtreeSepPt = 18.0,
             levelSepPt = 28.0,
             ringSepPt = 32.0,
             componentGapPt = 24.0,
             startAngleDeg = ~90.0,
             sweepDeg = 360.0,
             defaultNodeSize = {width = 14.0, height = 14.0},
             defaultNodeShape = GraphShape.Circle,
             nodeSize = fn _ => {width = 14.0, height = 14.0},
             nodeShape = fn _ => GraphShape.Circle,
             edgeLength = fn eid => 1.0 + 0.35 * Real.fromInt (eid mod 3),
             nodeHeight = fn _ => NONE,
             limits = GraphVizLimits.defaultLimits
           }
           val lPhylo = layout phyloOpts g
           val lCactus = layout defaultCactusOptions g
           fun drawOne (px, title, lay0 : GraphGeom.layout, fillCol, strokeCol) =
             let
               val lay = GraphGeom.fitToBox ({minX = px, minY = 26.0, maxX = px + 184.0, maxY = 178.0}, {marginPt = 8.0, preserveAspect = true}) lay0
               val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
               val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
                 Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (85, 105, 135))} :: acc) [] (#edges lay)
               val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
                 GraphShape.render {
                   shape = GraphShape.Circle, box = #box ng,
                   fill = SOME (Draw.Solid fillCol), stroke = SOME (Draw.Solid strokeCol), strokeStyle = sty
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
               drawOne (10.0, "Circular Phylogram", lPhylo, Color.fromRgb8 (230, 240, 255), Color.fromRgb8 (40, 80, 145)),
               drawOne (204.0, "Cactus Tangent Tree", lCactus, Color.fromRgb8 (230, 248, 236), Color.fromRgb8 (35, 125, 70))
             ]
           }
         end

     Example: `#mode defaultCactusOptions = CactusGroup` *)
  val defaultCactusOptions : options

  (* ---- Layout entry points ---- *)

  (* `layout opts g` computes a 2D tree or forest layout for `g`.

     Raises: `GraphError.GraphError` on invalid options, missing `root`, exceeded limits, or cycles under `StrictTree`.

     Example: `let val g = Graph.fromEdges Graph.Directed {nodes = [0, 1, 2], edges = [(0, 1, ()), (0, 2, ())]} val lay = layout defaultOptions g in Vector.length (#nodes lay) = 3 andalso Vector.length (#edges lay) = 2 end` *)
  val layout : options -> ('n, 'e) Graph.t -> GraphGeom.layout

  (* `layoutWithResult opts g` computes a 2D tree layout together with roots, spanning edges, and depth.

     Raises: `GraphError.GraphError` on invalid options, missing `root`, exceeded limits, or cycles under `StrictTree`.

     Example: `let val g = Graph.fromEdges Graph.Directed {nodes = [0, 1, 2, 3], edges = [(0, 1, ()), (2, 3, ())]} val r = layoutWithResult defaultOptions g in #componentCount r = 2 andalso List.length (#roots r) = 2 end` *)
  val layoutWithResult : options -> ('n, 'e) Graph.t -> result

  (* `layoutHierarchy opts h` lays out a `GraphHierarchy.t` cluster or dendrogram tree directly.

     Raises: `GraphError.GraphError` on invalid options or exceeded limits.

     Example: `let val h = GraphHierarchy.fromDendrogram {leafCount = 3, merges = [{left = 0, right = 1, height = 1.0}, {left = 3, right = 2, height = 2.0}]} val lay = layoutHierarchy defaultDendrogramOptions h in Vector.length (#nodes lay) = 5 end` *)
  val layoutHierarchy : options -> GraphHierarchy.t -> GraphGeom.layout

  (* `layoutHierarchyWithResult opts h` lays out `h` and returns structural root, edge, and depth metadata.

     Raises: `GraphError.GraphError` on invalid options or exceeded limits.

     Example: `let val h = GraphHierarchy.flat 3 val r = layoutHierarchyWithResult defaultOptions h in #componentCount r = 1 andalso #maxDepth r = 1 end` *)
  val layoutHierarchyWithResult : options -> GraphHierarchy.t -> result
end
