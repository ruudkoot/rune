(* Space-filling and hierarchical packing layouts: squarified/strip/slice-and-dice
   treemaps (patchwork), radial sunburst, linear icicle, Wang-Collins circle
   packing, osage clustered arrays, and elk.disco component rectangle packing.

   Area: Graphics *)
signature GRAPH_HIERARCHY_LAYOUT =
sig
  (* ---- Types ---- *)

  (* Space-filling or hierarchical packing algorithm.

     Figure: Comparison of squarified treemap, radial sunburst, linear icicle, and Wang-Collins circle packing.

         let
           val book = FontBook.default ()
           val h = GraphHierarchy.fromTree {
             root = 0,
             children = fn 0 => [1, 2] | 1 => [3, 4] | 2 => [5, 6] | _ => [],
             nodeCluster = fn u => 3 + (u mod 4),
             clusterCount = 7,
             nodeCount = 8
           }
           fun wt (cid : GraphHierarchy.cluster_id) =
             case cid of 3 => 4.0 | 4 => 2.0 | 5 => 3.0 | 6 => 1.0 | _ => 1.0
           fun renderOne (titleStr, modeVal, xOff, yOff) =
             let
               val opts : options = {
                 mode = modeVal,
                 orientation = TopDown,
                 packStrategy = PackSkyline,
                 bounds = {minX = 0.0, minY = 0.0, maxX = 160.0, maxY = 120.0},
                 paddingPt = 4.0,
                 gapPt = 3.0,
                 innerRadiusPt = 16.0,
                 ringWidthPt = 22.0,
                 startAngleDeg = ~90.0,
                 sweepDeg = 360.0,
                 targetAspect = 1.25,
                 clusterWeight = SOME wt,
                 nodeWeight = fn _ => 1.0,
                 defaultNodeSize = {width = 20.0, height = 20.0},
                 nodeSize = fn _ => {width = 20.0, height = 20.0},
                 limits = GraphVizLimits.defaultLimits
               }
               val res = layoutHierarchyWithResult opts h
               val lay = GraphGeom.fitToBox ({minX = xOff, minY = yOff + 20.0, maxX = xOff + 185.0, maxY = yOff + 150.0}, {marginPt = 8.0, preserveAspect = true}) (#layout res)
               val sty = {widthPt = 1.0, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
               val pal = #palette VizTheme.publication
               val cNodes = Vector.foldri (fn (idx, cg : GraphGeom.cluster_geom, acc) =>
                 let
                   val col = Vector.sub (pal, idx mod Vector.length pal)
                   val fill = Color.withAlpha 0.16 col
                   val rectN = Draw.FillAndStroke {
                     contours = DrawPath.rect (#box cg), rule = Draw.NonZero,
                     fill = Draw.Solid fill, style = sty, stroke = Draw.Solid col
                   }
                 in
                   rectN :: acc
                 end) [] (#clusters lay)
               val nNodes = Vector.foldri (fn (idx, ng : GraphGeom.node_geom, acc) =>
                 let
                   val col = Vector.sub (pal, idx mod Vector.length pal)
                 in
                   GraphShape.render {
                     shape = #shape ng,
                     box = #box ng,
                     fill = SOME (Draw.Solid (Color.withAlpha 0.65 col)),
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
               Draw.Group (lbl :: (cNodes @ nNodes))
             end
         in
           {
             widthPt = 400.0,
             heightPt = 330.0,
             background = SOME Color.white,
             root = Draw.Group [
               renderOne ("Squarified Treemap", TreemapSquarified, 10.0, 6.0),
               renderOne ("Radial Sunburst", PartitionSunburst, 205.0, 6.0),
               renderOne ("Linear Icicle", PartitionIcicle, 10.0, 168.0),
               renderOne ("Circle Packing", CirclePack, 205.0, 168.0)
             ]
           }
         end *)
  datatype hierarchy_mode =
      TreemapSquarified    (* Bruls-Huizing-van Wijk squarified treemap (`patchwork`). *)
    | TreemapStrip         (* Strip treemap optimizing mean row aspect ratio. *)
    | TreemapSliceAndDice  (* Alternating horizontal/vertical slice-and-dice treemap. *)
    | PartitionSunburst    (* Radial concentric ring partition (`ggraph` sunburst). *)
    | PartitionIcicle      (* Linear band partition (`ggraph` icicle). *)
    | CirclePack           (* Wang-Collins front-chain hierarchical circle packing. *)
    | OsageCluster         (* Graphviz `osage` clustered grid array packing. *)
    | DiscoPacking         (* Eclipse elk.disco connected-component rectangle packing. *)

  (* Growth direction for `PartitionIcicle` layouts. *)
  datatype icicle_orientation =
      TopDown
    | BottomUp
    | LeftRight
    | RightLeft

  (* Rectangle bin-packing heuristic for `DiscoPacking` and `packRects`. *)
  datatype pack_strategy =
      PackSkyline       (* Skyline bottom-left strip packing. *)
    | PackGuillotine    (* Guillotine best-short-side-fit free-rectangle splitting. *)
    | PackAspectOptimal (* Width-searched strip packing minimizing deviation from `targetAspect`. *)

  (* Radial sector geometry emitted for `PartitionSunburst` nodes and clusters. *)
  type sector_geom = {
    cluster : GraphHierarchy.cluster_id option,
    node : Graph.node_id option,
    center : Geom2d.point,
    innerRadius : real,
    outerRadius : real,
    startAngleRad : real,
    endAngleRad : real,
    depth : int
  }

  (* Circle geometry emitted for `CirclePack` nodes and clusters. *)
  type circle_geom = {
    cluster : GraphHierarchy.cluster_id option,
    node : Graph.node_id option,
    center : Geom2d.point,
    radius : real,
    depth : int
  }

  (* Configuration record controlling space-filling, partition, and packing layouts. *)
  type options = {
    mode : hierarchy_mode,
    orientation : icicle_orientation,
    packStrategy : pack_strategy,
    bounds : Geom2d.box,
    paddingPt : real,
    gapPt : real,
    innerRadiusPt : real,
    ringWidthPt : real,
    startAngleDeg : real,
    sweepDeg : real,
    targetAspect : real,
    clusterWeight : (GraphHierarchy.cluster_id -> real) option,
    nodeWeight : Graph.node_id -> real,
    defaultNodeSize : Geom2d.size,
    nodeSize : Graph.node_id -> Geom2d.size,
    limits : GraphVizLimits.limits
  }

  (* Detailed hierarchy layout result including radial sectors and packed circles. *)
  type result = {
    layout : GraphGeom.layout,
    sectors : sector_geom list,
    circles : circle_geom list,
    maxDepth : int
  }

  (* ---- Defaults ---- *)

  (* Default squarified treemap options inside a 400 x 300 pt canvas.

     Example: `#mode defaultOptions = TreemapSquarified` *)
  val defaultOptions : options

  (* Default sunburst radial partition options with 360-degree sweep.

     Example: `#mode defaultSunburstOptions = PartitionSunburst` *)
  val defaultSunburstOptions : options

  (* Default linear icicle partition options in `TopDown` orientation.

     Example: `#mode defaultIcicleOptions = PartitionIcicle` *)
  val defaultIcicleOptions : options

  (* Default Wang-Collins circle packing options.

     Example: `#mode defaultCirclePackOptions = CirclePack` *)
  val defaultCirclePackOptions : options

  (* Default `osage` clustered array packing options.

     Figure: Graphviz `osage` clustered array packing (`OsageCluster`) with nested clusters and routed edges.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Undirected {
             nodes = [0, 1, 2, 3, 4, 5, 6, 7],
             edges = [(0, 1, ()), (1, 2, ()), (2, 0, ()), (3, 4, ()), (4, 5, ()), (6, 7, ()), (2, 3, ()), (5, 6, ())]
           }
           val h = GraphHierarchy.fromTree {
             root = 0,
             children = fn 0 => [1, 2, 3] | _ => [],
             nodeCluster = fn u => if u < 3 then 1 else if u < 6 then 2 else 3,
             clusterCount = 4,
             nodeCount = 8
           }
           val rawLay = layoutWithHierarchy defaultOsageOptions (g, h)
           val lay = GraphGeom.fitToBox ({minX = 16.0, minY = 26.0, maxX = 344.0, maxY = 176.0}, {marginPt = 8.0, preserveAspect = true}) rawLay
           val pal = #palette VizTheme.publication
           val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
           val cNodes = Vector.foldr (fn (cg : GraphGeom.cluster_geom, acc) =>
             if #cluster cg = 0 then acc
             else
               let val col = Vector.sub (pal, (#cluster cg) mod Vector.length pal)
               in
                 Draw.FillAndStroke {
                   contours = DrawPath.roundedRect (#box cg, 5.0, 5.0),
                   rule = Draw.NonZero,
                   fill = Draw.Solid (Color.withAlpha 0.14 col),
                   style = sty,
                   stroke = Draw.Solid col
                 } :: acc
               end) [] (#clusters lay)
           val eNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
             Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (85, 100, 125))} :: acc) [] (#edges lay)
           val nNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
             GraphShape.render {
               shape = GraphShape.RoundedBox, box = #box ng,
               fill = SOME (Draw.Solid Color.white),
               stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
               strokeStyle = sty
             } :: acc) [] (#nodes lay)
           val p = FontLayout.layoutParagraph {
             book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
             lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
             wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
           } "Osage Clustered Array Packing"
           val lbl = Draw.Paragraph {origin = Geom2d.pt (180.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
         in
           {
             widthPt = 360.0,
             heightPt = 186.0,
             background = SOME Color.white,
             root = Draw.Group (lbl :: (cNodes @ eNodes @ nNodes))
           }
         end

     Example: `#mode defaultOsageOptions = OsageCluster` *)
  val defaultOsageOptions : options

  (* Default elk.disco connected-component rectangle packing options.

     Figure: `DiscoPacking` packing multiple disconnected components of varying sizes into a compact aspect-balanced frame.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Undirected {
             nodes = List.tabulate (12, fn i => i),
             edges = [
               (0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ()), (0, 2, ()),
               (4, 5, ()), (5, 6, ()), (6, 4, ()),
               (7, 8, ()), (8, 9, ()),
               (10, 11, ())
             ]
           }
           val rawLay = layout defaultDiscoOptions g
           val lay = GraphGeom.fitToBox ({minX = 16.0, minY = 26.0, maxX = 344.0, maxY = 172.0}, {marginPt = 8.0, preserveAspect = true}) rawLay
           val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
           val pal = #palette VizTheme.publication
           val cNodes = Vector.foldri (fn (idx, cg : GraphGeom.cluster_geom, acc) =>
             let val col = Vector.sub (pal, idx mod Vector.length pal)
             in
               Draw.FillAndStroke {
                 contours = DrawPath.roundedRect (#box cg, 4.0, 4.0),
                 rule = Draw.NonZero,
                 fill = Draw.Solid (Color.withAlpha 0.12 col),
                 style = sty,
                 stroke = Draw.Solid col
               } :: acc
             end) [] (#clusters lay)
           val eNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
             Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (70, 95, 130))} :: acc) [] (#edges lay)
           val nNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
             GraphShape.render {
               shape = GraphShape.Circle, box = #box ng,
               fill = SOME (Draw.Solid Color.white),
               stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
               strokeStyle = sty
             } :: acc) [] (#nodes lay)
           val p = FontLayout.layoutParagraph {
             book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
             lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
             wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
           } "elk.disco Component Rectangle Packing"
           val lbl = Draw.Paragraph {origin = Geom2d.pt (180.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
         in
           {
             widthPt = 360.0,
             heightPt = 182.0,
             background = SOME Color.white,
             root = Draw.Group (lbl :: (cNodes @ eNodes @ nNodes))
           }
         end

     Example: `#mode defaultDiscoOptions = DiscoPacking` *)
  val defaultDiscoOptions : options

  (* ---- Layout entry points ---- *)

  (* `layoutHierarchy opts h` lays out hierarchy `h` without graph edges.

     Raises: `GraphError.GraphError` on invalid options or exceeded limits.

     Example: `let val h = GraphHierarchy.flat 4 val lay = layoutHierarchy defaultOptions h in Vector.length (#nodes lay) = 4 end` *)
  val layoutHierarchy : options -> GraphHierarchy.t -> GraphGeom.layout

  (* `layoutHierarchyWithResult opts h` lays out `h` and returns sectors, circles, and max depth.

     Raises: `GraphError.GraphError` on invalid options or exceeded limits.

     Example: `let val h = GraphHierarchy.flat 3 val r = layoutHierarchyWithResult defaultCirclePackOptions h in List.length (#circles r) >= 3 end` *)
  val layoutHierarchyWithResult : options -> GraphHierarchy.t -> result

  (* `layoutWithHierarchy opts (g, h)` lays out graph `g` using cluster tree `h` and routes all edges of `g`.

     Raises: `GraphError.GraphError` on invalid options, node mismatch, or exceeded limits.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]} val h = GraphHierarchy.flat 3 val lay = layoutWithHierarchy defaultOptions (g, h) in Vector.length (#edges lay) = 2 end` *)
  val layoutWithHierarchy : options -> ('n, 'e) Graph.t * GraphHierarchy.t -> GraphGeom.layout

  (* `layout opts g` derives a cluster/community hierarchy from `g` automatically and computes the layout.

     Raises: `GraphError.GraphError` on invalid options or exceeded limits.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2, 3], edges = [(0, 1, ()), (2, 3, ())]} val lay = layout defaultDiscoOptions g in Vector.length (#nodes lay) = 4 end` *)
  val layout : options -> ('n, 'e) Graph.t -> GraphGeom.layout

  (* `layoutWithResult opts g` derives a hierarchy from `g` and returns the detailed `result`.

     Raises: `GraphError.GraphError` on invalid options or exceeded limits.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]} val r = layoutWithResult defaultSunburstOptions g in not (List.null (#sectors r)) end` *)
  val layoutWithResult : options -> ('n, 'e) Graph.t -> result

  (* ---- Standalone rectangle and component packing ---- *)

  (* `packRects strategy cfg rects` packs `(id, size)` rectangles with zero overlap and returns placed boxes and total size.

     Raises: `GraphError.GraphError` with `InvalidArgument` on negative sizes, negative `gapPt`, or non-positive `targetAspect`.

     Example: `let val (placed, tot) = packRects PackSkyline {gapPt = 4.0, targetAspect = 1.0} [(0, {width = 30.0, height = 20.0}), (1, {width = 25.0, height = 20.0})] in List.length placed = 2 andalso #width tot >= 30.0 end` *)
  val packRects : pack_strategy -> {gapPt : real, targetAspect : real} -> (int * Geom2d.size) list -> (int * Geom2d.box) list * Geom2d.size

  (* `packLayouts strategy cfg lays` translates and packs a list of component `GraphGeom.layout`s into one combined layout.

     Raises: `GraphError.GraphError` with `InvalidArgument` on negative `gapPt` or non-positive `targetAspect`.

     Example: `let val l0 = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, center = Geom2d.pt (10.0, 10.0), shape = GraphShape.Box}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val l1 = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 1, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, center = Geom2d.pt (10.0, 10.0), shape = GraphShape.Box}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val comb = packLayouts PackAspectOptimal {gapPt = 6.0, targetAspect = 1.0} [l0, l1] in Vector.length (#nodes comb) = 2 end` *)
  val packLayouts : pack_strategy -> {gapPt : real, targetAspect : real} -> GraphGeom.layout list -> GraphGeom.layout
end
