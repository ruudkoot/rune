(* Tier-2 polymorphic statistical graph aesthetic layer over `VizScale`,
   `VizLegend`, `VizFigure`, and `lib/graph` analytics.

   Supports ggraph and Gephi node/edge mappings, community detection coloring,
   centrality sizing, and small-multiple node/edge faceting.

   Area: Graphics *)
signature GRAPH_VIZ_STAT =
sig
  (* ---- Types ---- *)

  (* Aesthetic edge geometry family mirroring `ggraph` edge geoms. *)
  datatype edge_geom_kind =
      EdgeLink     (* Straight boundary-clipped edge segments. *)
    | EdgeArc      (* Smooth curved arc edges. *)
    | EdgeFan      (* Separated parallel fan arcs for multi-edges. *)
    | EdgeBend     (* Pronounced curved bends. *)
    | EdgeDiagonal (* Smooth funnel/cubic diagonal splines. *)
    | EdgeElbow    (* Manhattan orthogonal channel elbows. *)
    | EdgeBundle   (* Hierarchical edge bundling over clusters when present. *)
    | EdgeLoop     (* Self-loop teardrop curves. *)

  (* Community detection backend for `colorByCommunity`. *)
  datatype community_method =
      CommLouvain   (* Multilevel Louvain modularity optimization. *)
    | CommLeiden    (* Connected-community Leiden modularity refinement. *)
    | CommLabelProp (* Asynchronous label propagation. *)

  (* Centrality measure backend for `sizeByCentrality`. *)
  datatype centrality_method =
      CentDegree      (* Total vertex degree. *)
    | CentPageRank    (* Damped PageRank eigenvector score. *)
    | CentBetweenness (* Exact Brandes shortest-path betweenness. *)
    | CentCloseness   (* Harmonic closeness centrality. *)
    | CentEigenvector (* Dominant adjacency eigenvector centrality. *)

  (* Polymorphic typed statistical graph visualization specification.

     Figure: Typed `GraphVizStat` aesthetic projection colored by Louvain community and sized by PageRank centrality.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Undirected {
             nodes = ["A0", "A1", "A2", "A3", "B0", "B1", "B2", "B3"],
             edges = [
               (0, 1, 1.0), (1, 2, 1.0), (2, 3, 1.0), (3, 0, 1.0), (0, 2, 1.0),
               (4, 5, 1.0), (5, 6, 1.0), (6, 7, 1.0), (7, 4, 1.0), (4, 6, 1.0),
               (2, 4, 0.5)
             ]
           }
           val d =
             GraphViz.withTitle "Community Color + PageRank Size" (
               GraphViz.withSizePt (360.0, 220.0) (
                 GraphViz.diagram g))
           val st =
             sizeByCentrality CentPageRank (
               colorByCommunity CommLouvain (
                 nodeLabelBy (fn s => s) (
                   edgeWidthBy (fn w => w) (
                     fromDiagram d))))
         in
           toDraw book st
         end *)
  type ('n, 'e) t

  (* ---- Constructors and aesthetic mappings ---- *)

  (* `fromGraph g` lifts `Graph.t` into a statistical aesthetic specification.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, 1.0)]} val sc = toDraw (FontBook.default ()) (fromGraph g) in #widthPt sc > 0.0 end` *)
  val fromGraph : ('n, 'e) Graph.t -> ('n, 'e) t

  (* `fromDiagram d` lifts a configured `GraphViz.diagram` into a statistical specification.

     Example: `let val sc = toDraw (FontBook.default ()) (fromDiagram (GraphViz.chain () [0, 1])) in #widthPt sc > 0.0 end` *)
  val fromDiagram : ('n, 'e) GraphViz.diagram -> ('n, 'e) t

  (* `visualizeBy aes d` applies a record of typed node and edge aesthetic projections onto diagram `d`.

     Example: `let val d = GraphViz.chain 2.0 [("a", 1.0), ("b", 3.0)] val st = visualizeBy {nodeColor = SOME #1, nodeSize = SOME #2, nodeShape = NONE, nodeLabel = SOME #1, edgeColor = NONE, edgeWidth = SOME (fn w => w), edgeDash = NONE, edgeGeom = SOME EdgeArc} d val sc = toDraw (FontBook.default ()) st in #widthPt sc > 0.0 end` *)
  val visualizeBy : {
    nodeColor : ('n -> string) option,
    nodeSize : ('n -> real) option,
    nodeShape : ('n -> string) option,
    nodeLabel : ('n -> string) option,
    edgeColor : ('e -> string) option,
    edgeWidth : ('e -> real) option,
    edgeDash : ('e -> string) option,
    edgeGeom : edge_geom_kind option
  } -> ('n, 'e) GraphViz.diagram -> ('n, 'e) t

  (* `nodeColorBy f st` maps node attribute `f` categorically onto the theme palette with a discrete legend.

     Example: `let val st = nodeColorBy (fn s => s) (fromDiagram (GraphViz.chain () ["A", "B"])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end` *)
  val nodeColorBy : ('n -> string) -> ('n, 'e) t -> ('n, 'e) t

  (* `nodeColorContinuous cfg st` maps numeric node attribute `#value cfg` via perceptual `Oklab` colormap and colorbar.

     Example: `let val st = nodeColorContinuous {colormap = ColorPalette.viridis, label = SOME "Score", value = fn x => x} (fromDiagram (GraphViz.chain () [1.0, 2.0])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end` *)
  val nodeColorContinuous : {
    colormap : (real * Color.t) list,
    label : string option,
    value : 'n -> real
  } -> ('n, 'e) t -> ('n, 'e) t

  (* `nodeSizeBy f st` maps numeric node attribute `f` onto node radii via `VizScale.AreaLinear` with a size legend.

     Example: `let val st = nodeSizeBy (fn x => x) (fromDiagram (GraphViz.chain () [10.0, 40.0])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end` *)
  val nodeSizeBy : ('n -> real) -> ('n, 'e) t -> ('n, 'e) t

  (* `nodeShapeBy f st` maps categorical node attribute `f` onto distinct `GraphShape.t` symbols.

     Example: `let val st = nodeShapeBy (fn s => s) (fromDiagram (GraphViz.chain () ["in", "out"])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end` *)
  val nodeShapeBy : ('n -> string) -> ('n, 'e) t -> ('n, 'e) t

  (* `nodeLabelBy f st` maps node attribute `f` to node label strings.

     Example: `let val st = nodeLabelBy (fn s => s) (fromDiagram (GraphViz.chain () ["x", "y"])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end` *)
  val nodeLabelBy : ('n -> string) -> ('n, 'e) t -> ('n, 'e) t

  (* `edgeColorBy f st` maps categorical edge attribute `f` onto the theme palette.

     Example: `let val st = edgeColorBy (fn s => s) (fromDiagram (GraphViz.chain "rel" [0, 1])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end` *)
  val edgeColorBy : ('e -> string) -> ('n, 'e) t -> ('n, 'e) t

  (* `edgeColorContinuous cfg st` maps numeric edge attribute `#value cfg` across `#colormap cfg`. *)
  val edgeColorContinuous : {
    colormap : (real * Color.t) list,
    value : 'e -> real
  } -> ('n, 'e) t -> ('n, 'e) t

  (* `edgeWidthBy f st` scales numeric edge attribute `f` to stroke widths in points.

     Example: `let val st = edgeWidthBy (fn w => w) (fromDiagram (GraphViz.chain 3.0 [0, 1])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end` *)
  val edgeWidthBy : ('e -> real) -> ('n, 'e) t -> ('n, 'e) t

  (* `edgeDashBy f st` maps categorical edge attribute `f` to distinct dash patterns.

     Example: `let val st = edgeDashBy (fn s => s) (fromDiagram (GraphViz.chain "dashed" [0, 1])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end` *)
  val edgeDashBy : ('e -> string) -> ('n, 'e) t -> ('n, 'e) t

  (* `edgeGeom kind st` selects edge geometry `kind` (`EdgeLink`, `EdgeArc`, `EdgeFan`, `EdgeElbow`, `EdgeBundle`, etc.).

     Example: `let val st = edgeGeom EdgeArc (fromDiagram (GraphViz.chain () [0, 1])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end` *)
  val edgeGeom : edge_geom_kind -> ('n, 'e) t -> ('n, 'e) t

  (* ---- Direct lib/graph analytics bindings ---- *)

  (* `colorByCommunity method st` partitions the graph via `GraphCommunity` and colors nodes with a discrete legend.

     Example: `let val st = colorByCommunity CommLouvain (fromDiagram (GraphViz.cycle () [0, 1, 2, 3])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end` *)
  val colorByCommunity : community_method -> ('n, 'e) t -> ('n, 'e) t

  (* `sizeByCentrality method st` scores vertices via `GraphCentrality` and area-scales nodes with a size legend.

     Example: `let val st = sizeByCentrality CentDegree (fromDiagram (GraphViz.cycle () [0, 1, 2])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end` *)
  val sizeByCentrality : centrality_method -> ('n, 'e) t -> ('n, 'e) t

  (* ---- Small-multiple faceting ---- *)

  (* `facetNodes cfg st` splits nodes by `#by cfg` into a multi-panel `VizFigure.t` grid, optionally sharing one global layout.

     Figure (facet-nodes): Small-multiple `facetNodes` panels conditioning on node category with a shared layout.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Undirected {
             nodes = [("A", "x"), ("A", "y"), ("A", "z"), ("B", "u"), ("B", "v"), ("B", "w")],
             edges = [(0, 1, ()), (1, 2, ()), (0, 2, ()), (3, 4, ()), (4, 5, ()), (2, 3, ())]
           }
           val st = nodeLabelBy #2 (nodeColorBy #1 (fromGraph g))
         in
           VizFigure.toDraw book (facetNodes {by = #1, cols = 2, sharedLayout = true} st)
         end

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = ["A", "B"], edges = [(0, 1, ())]} val comp = VizFigure.compile (FontBook.default ()) (facetNodes {by = fn s => s, cols = 2, sharedLayout = false} (fromGraph g)) in Vector.length (#panels comp) = 2 end` *)
  val facetNodes : {
    by : 'n -> string,
    cols : int,
    sharedLayout : bool
  } -> ('n, 'e) t -> VizFigure.t

  (* `facetEdges cfg st` splits edges by `#by cfg` into a multi-panel `VizFigure.t` grid, optionally sharing one global layout.

     Figure: `facetEdges` small-multiple panels conditioning on edge kind (`control` vs `data`) with `nodeColorContinuous` and curved edges.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Directed {
             nodes = [("n0", 0.1), ("n1", 0.4), ("n2", 0.7), ("n3", 0.9), ("n4", 0.5)],
             edges = [
               (0, 1, "control"), (1, 2, "control"), (2, 3, "control"),
               (0, 4, "data"), (4, 2, "data"), (4, 3, "data"), (1, 3, "data")
             ]
           }
           val st =
             edgeGeom EdgeArc (
               edgeColorBy (fn k => k) (
                 nodeColorContinuous {colormap = ColorPalette.viridis, label = SOME "Load", value = #2} (
                   nodeLabelBy #1 (
                     fromGraph g))))
         in
           VizFigure.toDraw book (facetEdges {by = fn k => k, cols = 2, sharedLayout = true} st)
         end

     Example: `let val g = Graph.fromEdges Graph.Directed {nodes = [0, 1, 2], edges = [(0, 1, "a"), (1, 2, "b")]} val comp = VizFigure.compile (FontBook.default ()) (facetEdges {by = fn s => s, cols = 2, sharedLayout = true} (fromGraph g)) in Vector.length (#panels comp) = 2 end` *)
  val facetEdges : {
    by : 'e -> string,
    cols : int,
    sharedLayout : bool
  } -> ('n, 'e) t -> VizFigure.t

  (* ---- Lowering and rendering ---- *)

  (* `toDiagram st` materializes all aesthetic scales, legends, and analytics into a `GraphViz.diagram`. *)
  val toDiagram : ('n, 'e) t -> ('n, 'e) GraphViz.diagram

  (* `toPanel st` lowers `st` into a `VizFigure.panel` composable inside heterogeneous `VizFigure` layouts. *)
  val toPanel : ('n, 'e) t -> VizFigure.panel

  (* `toFigure st` wraps `st` as a single-panel `VizFigure.t`. *)
  val toFigure : ('n, 'e) t -> VizFigure.t

  (* `toDraw book st` compiles and renders `st` to a `Draw.scene`. *)
  val toDraw : FontBook.t -> ('n, 'e) t -> Draw.scene

  (* `toImage (book, opts) st` compiles and rasterizes `st` via `VizFigure.toImage`. *)
  val toImage : FontBook.t * VizText.image_options -> ('n, 'e) t -> Image.t
end
