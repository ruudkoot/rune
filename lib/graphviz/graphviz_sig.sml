(* Tier-1 fluent graph visualization builder over `Graph.t`, TikZ-inspired
   topology combinators, cluster collapse, warm-start/pinned layout hooks,
   interactive `compile` / `hitTestGraph` / `regionQuery`, and `VizFigure.panel` bridge.

   Area: Graphics *)
signature GRAPH_VIZ =
sig
  (* ---- Types ---- *)

  (* Layout engine selector unifying all 2D `lib/graphviz` layout families. *)
  datatype layout_engine =
      LayoutAuto                                       (* Chooses layered, tree, or force/multilevel automatically. *)
    | LayoutLayered of GraphLayered.options            (* 5-phase Sugiyama / dot / elk.layered / swimlane layout. *)
    | LayoutOrtho of GraphOrtho.options                (* Planarization, Tamassia/Kandinsky orthogonal, or metro layout. *)
    | LayoutForce of GraphForce.options                (* Stress majorization, ForceAtlas2, sfdp, FMMM, or IPSep-CoLa. *)
    | LayoutTree of GraphTree.options                  (* Tidy Reingold-Tilford, dendrogram, radial twopi, or balloon tree. *)
    | LayoutCircular of GraphCircular.options          (* Single-cycle sifting or circo biconnected ring layout. *)
    | LayoutHierarchy of GraphHierarchyLayout.options  (* Treemap, sunburst, icicle, circle pack, osage, or elk.disco. *)
    | LayoutRelational of GraphRelational.options      (* Arc, chord ribbon, hive plot, adjacency matrix, or focus rings. *)
    | LayoutFixed of GraphGeom.layout                  (* Uses caller-supplied precomputed `GraphGeom.layout` directly. *)

  (* Legend placement relative to the graph viewport. *)
  datatype legend_pos =
      LegendAuto         (* Places legend outside right when space permits or top-right otherwise. *)
    | LegendTopRight     (* Inside upper-right corner of the scene. *)
    | LegendTopLeft      (* Inside upper-left corner of the scene. *)
    | LegendBottomRight  (* Inside lower-right corner of the scene. *)
    | LegendBottomLeft   (* Inside lower-left corner of the scene. *)
    | LegendOutsideRight (* Reserved column to the right of the graph viewport. *)
    | LegendNone         (* Suppresses legend rendering. *)

  (* Recursive tree specification for the TikZ-inspired `tree` combinator. *)
  datatype 'n tikz_tree =
      Leaf of 'n                        (* Terminal leaf vertex labeled `'n`. *)
    | Branch of 'n * 'n tikz_tree list  (* Internal vertex labeled `'n` with ordered child subtrees. *)

  (* Semantic picking target returned by `hitTestGraph` and `regionQuery`. *)
  datatype hit_target =
      HitNode of Graph.node_id
    | HitEdge of Graph.edge_id
    | HitPort of {node : Graph.node_id, port : GraphPort.port_id}
    | HitCluster of GraphHierarchy.cluster_id
    | HitNodeLabel of Graph.node_id
    | HitEdgeLabel of Graph.edge_id
    | HitLegendItem of string

  (* Invertible affine coordinate mapping between layout world coordinates and screen points. *)
  type graph_view = {
    screenRectPt : Geom2d.box,
    worldBox : Geom2d.box,
    worldToScreen : Geom2d.point -> Geom2d.point,
    screenToWorld : Geom2d.point -> Geom2d.point
  }

  (* Interaction-ready compiled graph diagram with scene, layout, metrics, hits, and R-tree index.

     Figure: Compiled Sugiyama layered architecture diagram with clusters, shapes, and mathematical labels.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Directed {
             nodes = ["$\\mathcal{G}_0$", "Parse", "Infer", "Lower", "Emit"],
             edges = [(0, 1, "raw"), (1, 2, "AST"), (2, 3, "IR"), (3, 4, "RBC"), (1, 3, "fast")]
           }
           val h = GraphHierarchy.fromTree {
             root = 0,
             children = fn 0 => [1, 2] | _ => [],
             nodeCluster = fn u => if u <= 2 then 1 else 2,
             clusterCount = 3,
             nodeCount = 5
           }
           val d =
             withTitle "Compiler Pipeline ($\\lambda$-IR)" (
               withClusters h (
                 withClusterLabel (fn 1 => SOME "Frontend" | 2 => SOME "Backend" | _ => NONE) (
                   withNodeLabel (fn (_, s) => SOME s) (
                     withEdgeLabel (fn (_, s) => SOME s) (
                       withSizePt (360.0, 230.0) (diagram g))))))
         in
           toDraw book d
         end *)
  type compiled_graph = {
    scene : Draw.scene,
    layout : GraphGeom.layout,
    metrics : LayoutMetrics.t,
    view : graph_view,
    hits : (int * hit_target) vector,
    spatialIndex : Geom2dSpatial.rtree
  }

  (* Immutable fluent diagram builder over `('n, 'e) Graph.t`. *)
  type ('n, 'e) diagram

  (* ---- Diagram constructors ---- *)

  (* `diagram g` wraps immutable graph `g` in a default `GraphViz` diagram builder.

     Example: `Graph.nodeCount (graphOf (diagram (Graph.empty Graph.Directed))) = 0` *)
  val diagram : ('n, 'e) Graph.t -> ('n, 'e) diagram

  (* `fromEdges dir spec` constructs a graph via `Graph.fromEdges` and wraps it in a diagram.

     Raises: `GraphError.GraphError` on invalid node indices or exceeded limits.

     Example: `Graph.edgeCount (graphOf (fromEdges Graph.Directed {nodes = ["a", "b"], edges = [(0, 1, ())]})) = 1` *)
  val fromEdges : Graph.direction -> {nodes : 'n list, edges : (int * int * 'e) list} -> ('n, 'e) diagram

  (* ---- TikZ-inspired topology combinators ---- *)

  (* `chain edgeData nodes` builds a directed linear chain `n0 -> n1 -> ... -> nk`.

     Example: `Graph.edgeCount (graphOf (chain () ["A", "B", "C"])) = 2` *)
  val chain : 'e -> 'n list -> ('n, 'e) diagram

  (* `cycle edgeData nodes` builds an undirected cycle `n0 - n1 - ... - nk - n0`.

     Example: `Graph.edgeCount (graphOf (cycle () [0, 1, 2, 3])) = 4` *)
  val cycle : 'e -> 'n list -> ('n, 'e) diagram

  (* `tree edgeData t` builds a directed tree diagram from recursive specification `t`.

     Example: `Graph.nodeCount (graphOf (tree () (Branch ("r", [Leaf "a", Leaf "b"])))) = 3` *)
  val tree : 'e -> 'n tikz_tree -> ('n, 'e) diagram

  (* `grid cfg mkNode` builds an undirected `rows x cols` 4-connected lattice diagram.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `rows < 0` or `cols < 0`, or `LimitExceeded`.

     Figure: Gallery of TikZ-inspired topology combinators (`chain`, `cycle`, `tree`, and `grid`) composed in a 2 x 2 `VizFigure.grid`.

         let
           val book = FontBook.default ()
           val dChain =
             withSizePt (175.0, 125.0) (
               withTitle "chain" (
                 withNodeLabel (fn (_, s) => SOME s) (
                   chain () ["$x_0$", "$x_1$", "$x_2$", "$x_3$"])))
           val dCycle =
             withSizePt (175.0, 125.0) (
               withTitle "cycle" (
                 withTheme GraphTheme.tikz (
                   withNodeLabel (fn (_, i) => SOME (Int.toString i)) (
                     cycle () [0, 1, 2, 3, 4]))))
           val dTree =
             withSizePt (175.0, 125.0) (
               withTitle "tree" (
                 withNodeLabel (fn (_, s) => SOME s) (
                   tree () (Branch ("R", [Branch ("L", [Leaf "a", Leaf "b"]), Leaf "c"])))))
           val dGrid =
             withSizePt (175.0, 125.0) (
               withTitle "grid 2x3" (
                 withTheme GraphTheme.gephi (
                   grid {rows = 2, cols = 3, edgeData = ()} (fn (r, c) => (r, c)))))
         in
           VizFigure.toDraw book
             (VizFigure.withTitle "TikZ Topology Combinators"
               (VizFigure.grid {rows = 2, cols = 2, gapPt = 10.0} [
                 VizFigure.single (toPanel dChain),
                 VizFigure.single (toPanel dCycle),
                 VizFigure.single (toPanel dTree),
                 VizFigure.single (toPanel dGrid)
               ]))
         end

     Example: `Graph.nodeCount (graphOf (grid {rows = 2, cols = 3, edgeData = ()} (fn (r, c) => (r, c)))) = 6` *)
  val grid : {rows : int, cols : int, edgeData : 'e} -> (int * int -> 'n) -> ('n, 'e) diagram

  (* `cluster name d` wraps all nodes of `d` in a named compound cluster hierarchy.

     Example: `let val sc = toDraw (FontBook.default ()) (cluster "Group" (chain () ["a", "b"])) in #widthPt sc > 0.0 end` *)
  val cluster : string -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `connect (d1, d2) bridges` forms the disjoint union of `d1` and `d2` plus `(uInD1, vInD2, data)` bridge edges.

     Raises: `GraphError.GraphError` with `InvalidNode` if any bridge endpoint does not exist in its diagram.

     Example: `Graph.edgeCount (graphOf (connect (chain () [0, 1], chain () [2, 3]) [(1, 0, ())])) = 3` *)
  val connect : ('n, 'e) diagram * ('n, 'e) diagram -> (Graph.node_id * Graph.node_id * 'e) list -> ('n, 'e) diagram

  (* ---- Layout, routing, overlap, and labeling modifiers ---- *)

  (* `withLayout eng d` selects layout engine `eng` for diagram `d`.

     Example: `case layoutEngineOf (withLayout (LayoutCircular GraphCircular.defaultOptions) (chain () [0, 1])) of LayoutCircular _ => true | _ => false` *)
  val withLayout : layout_engine -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withRouting opts d` enables explicit edge routing pass `GraphRoute.routeEdges opts` after layout.

     Example: `let val cg = compile (FontBook.default ()) (withRouting (GraphRoute.withMode GraphRoute.RouteCurved GraphRoute.defaultOptions) (chain () [0, 1])) in Vector.length (#edges (#layout cg)) = 1 end` *)
  val withRouting : GraphRoute.options -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withBundling opts d` enables Holten hierarchical edge bundling over the diagram's `GraphHierarchy.t`.

     Example: `let val cg = compile (FontBook.default ()) (withBundling GraphRoute.defaultHolten (cluster "C" (chain () [0, 1]))) in Vector.length (#edges (#layout cg)) = 1 end` *)
  val withBundling : GraphRoute.holten_options -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withOverlap opts d` applies node overlap removal or compaction `GraphOverlap.removeOverlaps opts` after layout.

     Example: `let val cg = compile (FontBook.default ()) (withOverlap GraphOverlap.defaultOptions (cycle () [0, 1, 2])) in Real.== (LayoutMetrics.nodeOverlapArea (#layout cg), 0.0) end` *)
  val withOverlap : GraphOverlap.options -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withLabels opts d` configures `GraphLabel.options` for label placement and overlap elimination.

     Example: `let val opts = GraphLabel.defaultOptions (FontBook.default ()) val cg = compile (FontBook.default ()) (withLabels opts (chain () [0, 1])) in Vector.length (#nodes (#layout cg)) = 2 end` *)
  val withLabels : GraphLabel.options -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* ---- Visual themes, titles, legends, and viewport ---- *)

  (* `withTheme th d` applies `GraphTheme.t` `th` for colors, shapes, typography, and shadows.

     Example: `#name (#base (themeOf (withTheme GraphTheme.dark (chain () [0])))) = "dark"` *)
  val withTheme : GraphTheme.t -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withTitle title d` sets the diagram header title rendered with inline LaTeX math support.

     Example: `let val sc = toDraw (FontBook.default ()) (withTitle "Graph $G$" (chain () [0, 1])) in #heightPt sc > 0.0 end` *)
  val withTitle : string -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withSubtitle sub d` sets an optional secondary subtitle below the diagram title.

     Example: `let val sc = toDraw (FontBook.default ()) (withSubtitle "Sub" (withTitle "Top" (chain () [0, 1]))) in #heightPt sc > 0.0 end` *)
  val withSubtitle : string -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withLegend entries d` attaches discrete `VizLegend` swatch/shape/line entries to `d`.

     Example: `let val cg = compile (FontBook.default ()) (withLegend [{label = "A", color = Color.black, dash = [], isPatch = true, marker = VizLegend.MarkerNone, tagId = 0}] (chain () [0, 1])) in List.length (hitTestGraph (cg, Geom2d.pt (0.0, 0.0), 1.0)) >= 0 end` *)
  val withLegend : VizLegend.entry list -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withColorbar spec d` attaches a continuous perceptual Oklab colorbar legend to `d`. *)
  val withColorbar : VizLegend.colorbar_spec -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withSizeLegend spec d` attaches a nested bubble/node-size legend to `d`. *)
  val withSizeLegend : VizLegend.size_legend_spec -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withLegendPosition pos d` sets legend placement `pos` on `d`. *)
  val withLegendPosition : legend_pos -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withSizePt (w, h) d` sets explicit output scene dimensions `(w, h)` in points.

     Example: `let val sc = toDraw (FontBook.default ()) (withSizePt (240.0, 160.0) (chain () [0, 1])) in Real.== (#widthPt sc, 240.0) andalso Real.== (#heightPt sc, 160.0) end` *)
  val withSizePt : real * real -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withLimits lim d` enforces `GraphVizLimits.limits` across layout, routing, and label stages. *)
  val withLimits : GraphVizLimits.limits -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* ---- Ports, hierarchy, swimlanes, constraints, collapse, and incremental state ---- *)

  (* `withPorts cfg d` attaches per-node and per-edge ELK/Graphviz port specifications to `d`. *)
  val withPorts : {
    nodePorts : Graph.node_id -> GraphLayered.node_port_config option,
    edgePorts : Graph.edge_id -> GraphLayered.edge_port_config option
  } -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withClusters h d` attaches nested compound cluster hierarchy `h` to `d`. *)
  val withClusters : GraphHierarchy.t -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withSwimlanes (orient, lanes) d` partitions nodes into contiguous yFiles-style swimlanes. *)
  val withSwimlanes : GraphLayered.swimlane_orientation * GraphLayered.swimlane_spec list -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withConstraints cfg d` attaches layered rank constraints and IPSep-CoLa force constraints to `d`. *)
  val withConstraints : {
    rankConstraints : GraphLayered.rank_constraint list,
    forceConstraints : GraphForce.constraint list
  } -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withCollapsedClusters cids d` collapses each listed cluster in `d`'s hierarchy into a proxy super-node.

     Figure: Expanded nested cluster hierarchy compared against `withCollapsedClusters` contracting cluster 1 into a proxy super-node.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Directed {
             nodes = ["a", "b", "c", "d", "e"],
             edges = [(0, 1, ()), (1, 2, ()), (0, 2, ()), (2, 3, ()), (3, 4, ()), (1, 4, ())]
           }
           val h = GraphHierarchy.fromTree {
             root = 0,
             children = fn 0 => [1, 2] | _ => [],
             nodeCluster = fn u => if u < 3 then 1 else 2,
             clusterCount = 3,
             nodeCount = 5
           }
           val base =
             withSizePt (180.0, 150.0) (
               withClusters h (
                 withClusterLabel (fn 1 => SOME "Subsys A" | 2 => SOME "Subsys B" | _ => NONE) (
                   withNodeLabel (fn (_, s) => SOME s) (
                     diagram g))))
           val dExp = withTitle "Expanded Clusters" base
           val dCol = withTitle "Collapsed (Cluster 1)" (withCollapsedClusters [1] base)
         in
           VizFigure.toDraw book
             (VizFigure.row 10.0 [VizFigure.single (toPanel dExp), VizFigure.single (toPanel dCol)])
         end

     Example: `let val h = GraphHierarchy.fromTree {root = 0, children = fn 0 => [1, 2] | _ => [], nodeCluster = fn u => if u < 2 then 1 else 2, clusterCount = 3, nodeCount = 4} val d = withCollapsedClusters [1] (withClusters h (chain () [0, 1, 2, 3])) val cg = compile (FontBook.default ()) d in Vector.length (#nodes (#layout cg)) = 3 end` *)
  val withCollapsedClusters : GraphHierarchy.cluster_id list -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withWarmStart lay d` seeds iterative force/stress or ortho layouts from prior `GraphGeom.layout` `lay`. *)
  val withWarmStart : GraphGeom.layout -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withPinned pins d` fixes the listed `(node_id, point)` positions during force/stress layout. *)
  val withPinned : (Graph.node_id * Geom2d.point) list -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* ---- Per-element aesthetic and label callbacks ---- *)

  (* `withNodeShape f d` sets node shape callback `f (nodeId, nodeData)`. *)
  val withNodeShape : (Graph.node_id * 'n -> GraphShape.t) -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withNodeSize f d` sets node size callback `f (nodeId, nodeData)`. *)
  val withNodeSize : (Graph.node_id * 'n -> Geom2d.size) -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withNodeFill f d` sets node fill color callback `f (nodeId, nodeData)`. *)
  val withNodeFill : (Graph.node_id * 'n -> Color.t) -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withNodeStroke f d` sets node border stroke color callback `f (nodeId, nodeData)`. *)
  val withNodeStroke : (Graph.node_id * 'n -> Color.t) -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withNodeLabel f d` sets node label callback `f (nodeId, nodeData)`. *)
  val withNodeLabel : (Graph.node_id * 'n -> string option) -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withNodeLabelMode f d` sets internal/external placement mode per node. *)
  val withNodeLabelMode : (Graph.node_id * 'n -> GraphLabel.node_label_mode) -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withEdgeColor f d` sets edge stroke color callback `f (edgeId, edgeData)`. *)
  val withEdgeColor : (Graph.edge_id * 'e -> Color.t) -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withEdgeWidth f d` sets edge stroke width callback `f (edgeId, edgeData)` in points. *)
  val withEdgeWidth : (Graph.edge_id * 'e -> real) -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withEdgeDash f d` sets edge dash pattern callback `f (edgeId, edgeData)`. *)
  val withEdgeDash : (Graph.edge_id * 'e -> real list) -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withEdgeLabel f d` sets edge label callback `f (edgeId, edgeData)`. *)
  val withEdgeLabel : (Graph.edge_id * 'e -> string option) -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withEdgeLabelPos f d` sets edge label anchor position mode per edge. *)
  val withEdgeLabelPos : (Graph.edge_id * 'e -> GraphLabel.edge_label_pos) -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withArrowHead f d` sets arrowhead specification callback `f (edgeId, edgeData)`. *)
  val withArrowHead : (Graph.edge_id * 'e -> DrawArrow.spec) -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withArrowTail f d` sets arrowtail specification callback `f (edgeId, edgeData)`. *)
  val withArrowTail : (Graph.edge_id * 'e -> DrawArrow.spec) -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withClusterLabel f d` sets cluster title callback `f clusterId`. *)
  val withClusterLabel : (GraphHierarchy.cluster_id -> string option) -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* `withClusterFill f d` sets cluster background fill callback `f clusterId`. *)
  val withClusterFill : (GraphHierarchy.cluster_id -> Color.t) -> ('n, 'e) diagram -> ('n, 'e) diagram

  (* ---- Inspection ---- *)

  (* `graphOf d` returns the underlying `Graph.t` stored in diagram `d`. *)
  val graphOf : ('n, 'e) diagram -> ('n, 'e) Graph.t

  (* `themeOf d` returns the `GraphTheme.t` currently configured on `d`. *)
  val themeOf : ('n, 'e) diagram -> GraphTheme.t

  (* `layoutEngineOf d` returns the `layout_engine` currently configured on `d`. *)
  val layoutEngineOf : ('n, 'e) diagram -> layout_engine

  (* ---- Compilation, picking, VizFigure bridge, and rendering ---- *)

  (* `compile book d` lays out, routes, places labels, builds the `Draw.scene`, and populates hit/R-tree indices.

     Raises: `GraphError.GraphError` on invalid options, invalid collapsed clusters, or exceeded limits.

     Example: `let val cg = compile (FontBook.default ()) (withNodeLabel (fn (u, _) => SOME (Int.toString u)) (chain () [0, 1, 2])) val ng = valOf (GraphGeom.findNode (#layout cg, 0)) in case hitTestGraph (cg, #center ng, 2.0) of HitNode 0 :: _ => true | HitNodeLabel 0 :: _ => true | _ => false end` *)
  val compile : FontBook.t -> ('n, 'e) diagram -> compiled_graph

  (* `hitTestGraph (cg, pt, tolPt)` returns semantic `hit_target`s under screen point `pt` within `tolPt`, topmost first.

     Example: `let val cg = compile (FontBook.default ()) (chain () [0, 1]) in List.length (hitTestGraph (cg, Geom2d.pt (~999.0, ~999.0), 1.0)) = 0 end` *)
  val hitTestGraph : compiled_graph * Geom2d.point * real -> hit_target list

  (* `regionQuery (cg, box)` returns all semantic `hit_target`s whose screen boxes intersect `box` via `Geom2dSpatial`.

     Example: `let val cg = compile (FontBook.default ()) (chain () [0, 1]) in List.length (regionQuery (cg, #screenRectPt (#view cg))) >= 2 end` *)
  val regionQuery : compiled_graph * Geom2d.box -> hit_target list

  (* `toPanel d` wraps diagram `d` as a heterogeneous `VizFigure.panel` carrying a shifted `compiled_graph` payload.

     Example: `let val fig = VizFigure.single (toPanel (chain () [0, 1])) val comp = VizFigure.compile (FontBook.default ()) fig in Vector.length (#panels comp) = 1 end` *)
  val toPanel : ('n, 'e) diagram -> VizFigure.panel

  (* `extractPanels comp` extracts all `GraphViz` `compiled_graph`s from a `VizFigure.compiled`, shifted to final panel coordinates.

     Example: `let val fig = VizFigure.row 10.0 [VizFigure.single (toPanel (chain () [0, 1])), VizFigure.single (toPanel (cycle () [0, 1, 2]))] val comp = VizFigure.compile (FontBook.default ()) fig in List.length (extractPanels comp) = 2 end` *)
  val extractPanels : VizFigure.compiled -> compiled_graph list

  (* `toDraw book d` compiles `d` and returns its pure `Draw.scene`.

     Raises: `GraphError.GraphError` on invalid options or exceeded limits.

     Example: `let val sc = toDraw (FontBook.default ()) (chain () [0, 1]) in #widthPt sc > 0.0 andalso #heightPt sc > 0.0 end` *)
  val toDraw : FontBook.t -> ('n, 'e) diagram -> Draw.scene

  (* `toImage (book, cfg) d` compiles `d` and rasterizes it at `#dpi cfg` into an `Image.t`.

     Raises: `GraphError.GraphError` on invalid options or `DrawRaster.RasterLimitError` on invalid dimensions/DPI.

     Example: `let val img = toImage (FontBook.default (), {dpi = 72.0}) (withSizePt (80.0, 60.0) (chain () [0, 1])) in Image.width img = 80 andalso Image.height img = 60 end` *)
  val toImage : FontBook.t * {dpi : real} -> ('n, 'e) diagram -> Image.t
end
