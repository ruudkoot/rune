(* 3D graph visualization lowered to `Draw3d.scene3d` with `Billboard3d`
   labels, `Tagged3d` picking, and `VizFigure.panel` bridging.

   Supports 3D Fruchterman-Reingold, 3D Stress Majorization, 3D Multilevel,
   and Spherical layouts with `BspExactVector`, `DepthSortPainter`, and
   `rasterizeZBuffer`.

   Area: Graphics *)
signature GRAPH_VIZ_3D =
sig
  (* ---- Types ---- *)

  (* 3D graph layout algorithm.

     Figure: Side-by-side 3D graph layouts comparing `StressMajorization3d` on a triangular prism and `ForceFr3d` on a bipartite cube via `toPanel3d`.

         let
           val book = FontBook.default ()
           val gPrism = Graph.fromEdges Graph.Undirected {
             nodes = [0, 1, 2, 3, 4, 5],
             edges = [(0, 1, ()), (1, 2, ()), (2, 0, ()), (3, 4, ()), (4, 5, ()), (5, 3, ()), (0, 3, ()), (1, 4, ()), (2, 5, ())]
           }
           val gK33 = Graph.fromEdges Graph.Undirected {
             nodes = [0, 1, 2, 3, 4, 5],
             edges = [(0, 3, ()), (0, 4, ()), (0, 5, ()), (1, 3, ()), (1, 4, ()), (1, 5, ()), (2, 3, ()), (2, 4, ()), (2, 5, ())]
           }
           val dStress =
             withSizePt (184.0, 156.0) (
               withTitle "StressMajorization3d" (
                 withAlgorithm StressMajorization3d (
                   withNodeColor (fn (u, _) => Vector.sub (#palette VizTheme.publication, u mod 3)) (
                     diagram3d gPrism))))
           val dFr =
             withSizePt (184.0, 156.0) (
               withTitle "ForceFr3d (K3,3)" (
                 withAlgorithm ForceFr3d (
                   withTheme GraphTheme.dark (
                     withNodeColor (fn (u, _) => if u < 3 then Color.fromRgb8 (100, 195, 255) else Color.fromRgb8 (255, 165, 95)) (
                       diagram3d gK33)))))
         in
           VizFigure.toDraw book
             (VizFigure.row 10.0 [VizFigure.single (toPanel3d dStress), VizFigure.single (toPanel3d dFr)])
         end *)
  datatype algorithm =
      ForceFr3d            (* 3D Fruchterman-Reingold spring-electrical layout with cooling. *)
    | StressMajorization3d (* 3D Gansner-Koren-North stress majorization via `SparseKrylov.cg`. *)
    | Multilevel3d         (* Coarsened multilevel 3D layout via GraphCommunity.coarsen. *)
    | Spherical3d          (* Geodesic Fibonacci-sphere embedding with neighbor smoothing. *)

  (* Orbit camera configuration in spherical coordinates around the graph centroid. *)
  type camera_config = {
    azimuthDeg : real,
    elevationDeg : real,
    distance : real,
    fovYDeg : real
  }

  (* Semantic picking target propagated from `Draw3d.Tagged3d` to 2D `Draw.hitTest`. *)
  datatype hit_target3d =
      HitNode3d of Graph.node_id
    | HitEdge3d of Graph.edge_id

  (* Compiled 3D graph containing both `Draw3d.scene3d` and projected 2D `Draw.scene`.

     Figure: 3D cube-octahedron graph rendered via `GraphViz3d` with `Spherical3d` layout, `BspExactVector` projection, and `Billboard3d` labels.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Undirected {
             nodes = ["0", "1", "2", "3", "4", "5", "6", "7"],
             edges = [
               (0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ()),
               (4, 5, ()), (5, 6, ()), (6, 7, ()), (7, 4, ()),
               (0, 4, ()), (1, 5, ()), (2, 6, ()), (3, 7, ())
             ]
           }
           val d3 =
             withSizePt (360.0, 240.0) (
               withTitle "3D Cube Graph (Spherical + BSP)" (
                 withAlgorithm Spherical3d (
                   withNodeLabel (fn (_, s) => SOME ("$v_{" ^ s ^ "}$")) (
                     diagram3d g))))
         in
           toDraw book d3
         end *)
  type compiled3d = {
    scene3d : Draw3d.scene3d,
    scene : Draw.scene,
    layout : GraphGeom.layout3d,
    viewBoxPt : Geom2d.box,
    hits : (int * hit_target3d) vector
  }

  (* Immutable fluent 3D graph diagram builder. *)
  type ('n, 'e) diagram3d

  (* ---- Defaults and constructors ---- *)

  (* Default 3D orbit camera (`azimuthDeg = 38.0`, `elevationDeg = 24.0`, `distance = 4.2`, `fovYDeg = 42.0`).

     Example: `Real.== (#distance defaultCamera, 4.2)` *)
  val defaultCamera : camera_config

  (* `diagram3d g` wraps immutable graph `g` in a default 3D graph diagram builder.

     Example: `Vector.length (#nodes (layout3d (diagram3d (Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]})))) = 2` *)
  val diagram3d : ('n, 'e) Graph.t -> ('n, 'e) diagram3d

  (* ---- Modifiers ---- *)

  (* `withAlgorithm alg d` selects 3D layout algorithm `alg`. *)
  val withAlgorithm : algorithm -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d

  (* `withHsr mode d` selects `Draw3d.hsr_mode` (`BspExactVector` or `DepthSortPainter`). *)
  val withHsr : Draw3d.hsr_mode -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d

  (* `withCamera cam d` sets orbit camera configuration `cam`. *)
  val withCamera : camera_config -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d

  (* `withTheme th d` applies `GraphTheme.t` `th` for colors and typography. *)
  val withTheme : GraphTheme.t -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d

  (* `withTitle title d` sets an optional centered diagram title. *)
  val withTitle : string -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d

  (* `withSizePt (w, h) d` sets the viewport dimensions `(w, h)` in points. *)
  val withSizePt : real * real -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d

  (* `withNodeColor f d` sets node color callback `f (nodeId, nodeData)`. *)
  val withNodeColor : (Graph.node_id * 'n -> Color.t) -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d

  (* `withNodeRadius f d` sets node marker radius callback `f (nodeId, nodeData)` in points. *)
  val withNodeRadius : (Graph.node_id * 'n -> real) -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d

  (* `withNodeLabel f d` sets optional `Billboard3d` label callback `f (nodeId, nodeData)`. *)
  val withNodeLabel : (Graph.node_id * 'n -> string option) -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d

  (* `withEdgeColor f d` sets 3D edge color callback `f (edgeId, edgeData)`. *)
  val withEdgeColor : (Graph.edge_id * 'e -> Color.t) -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d

  (* `withEdgeWidth f d` sets 3D edge stroke width callback `f (edgeId, edgeData)` in points. *)
  val withEdgeWidth : (Graph.edge_id * 'e -> real) -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d

  (* `withSeed s d` sets the deterministic PRNG seed for 3D layout initialization. *)
  val withSeed : Word64.word -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d

  (* `withIterations k d` sets the maximum solver iteration count `k`. *)
  val withIterations : int -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d

  (* `withLimits lim d` attaches `GraphVizLimits.limits` `lim` to `d`. *)
  val withLimits : GraphVizLimits.limits -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d

  (* ---- Layout, compilation, picking, and rendering ---- *)

  (* `layout3d d` computes the resolved `GraphGeom.layout3d` for `d`.

     Raises: `GraphError.GraphError` on invalid options or exceeded limits.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]} val l = layout3d (withAlgorithm StressMajorization3d (diagram3d g)) in Vector.length (#nodes l) = 3 andalso Vector.length (#edges l) = 2 end` *)
  val layout3d : ('n, 'e) diagram3d -> GraphGeom.layout3d

  (* `toScene3d book d` lowers `d` into a `Draw3d.scene3d` with `Tagged3d` and `Billboard3d` nodes.

     Raises: `GraphError.GraphError` on invalid options or exceeded limits.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val sc = toScene3d (FontBook.default ()) (diagram3d g) in Real.== (#widthPt sc, 360.0) end` *)
  val toScene3d : FontBook.t -> ('n, 'e) diagram3d -> Draw3d.scene3d

  (* `compile book d` lays out, projects via `Draw3d.projectTo2d`, and indexes semantic 3D hit targets.

     Raises: `GraphError.GraphError` on invalid options or exceeded limits.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val c = compile (FontBook.default ()) (diagram3d g) in Vector.length (#hits c) >= 2 end` *)
  val compile : FontBook.t -> ('n, 'e) diagram3d -> compiled3d

  (* `hitTest3d (comp, pt, tolPt)` returns semantic 3D targets hit at screen point `pt` within `tolPt`.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val c = compile (FontBook.default ()) (diagram3d g) in List.length (hitTest3d (c, Geom2d.pt (~999.0, ~999.0), 1.0)) = 0 end` *)
  val hitTest3d : compiled3d * Geom2d.point * real -> hit_target3d list

  (* `toPanel3d d` wraps 3D diagram `d` as a `VizFigure.panel` composable with 2D plots and graphs.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val comp = VizFigure.compile (FontBook.default ()) (VizFigure.single (toPanel3d (diagram3d g))) in Vector.length (#panels comp) = 1 end` *)
  val toPanel3d : ('n, 'e) diagram3d -> VizFigure.panel

  (* `extractPanels3d comp` extracts all `GraphViz3d` `compiled3d` payloads from a `VizFigure.compiled`.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val comp = VizFigure.compile (FontBook.default ()) (VizFigure.single (toPanel3d (diagram3d g))) in List.length (extractPanels3d comp) = 1 end` *)
  val extractPanels3d : VizFigure.compiled -> compiled3d list

  (* `toDraw book d` projects `d` to a 2D `Draw.scene` via `Draw3d.projectTo2d`.

     Raises: `GraphError.GraphError` on invalid options or exceeded limits.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val sc = toDraw (FontBook.default ()) (diagram3d g) in #widthPt sc > 0.0 end` *)
  val toDraw : FontBook.t -> ('n, 'e) diagram3d -> Draw.scene

  (* `toImage (book, opts) d` renders `d` directly into an `Image.t` via `Draw3d.rasterizeZBuffer`.

     Raises: `GraphError.GraphError` on invalid limits or `DrawRaster.RasterLimitError` on invalid dimensions/DPI.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val img = toImage (FontBook.default (), {dpi = 72.0, supersample = 1}) (withSizePt (40.0, 40.0) (diagram3d g)) in Image.width img = 40 andalso Image.height img = 40 end` *)
  val toImage : FontBook.t * VizText.image_options -> ('n, 'e) diagram3d -> Image.t
end
