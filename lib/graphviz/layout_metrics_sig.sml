(* Quantitative aesthetic quality evaluator over resolved `GraphGeom.layout`
   instances: crossings, overlaps, edge length stats, stress, bends, angular
   resolution, area, aspect ratio, and symmetry.

   Area: Graphics *)
signature LAYOUT_METRICS =
sig
  (* ---- Types ---- *)

  (* Quantitative aesthetic summary for a resolved 2D graph layout. *)
  type t = {
    crossings : int,
    edgeNodeOverlaps : int,
    nodeOverlapArea : real,
    labelOverlaps : int,
    totalEdgeLength : real,
    meanEdgeLength : real,
    edgeLengthVariance : real,
    edgeLengthCv : real,
    normalizedStress : real,
    bendCount : int,
    minAngularResolutionDeg : real,
    bboxArea : real,
    aspectRatio : real,
    symmetryScore : real
  }

  (* ---- Evaluators ---- *)

  (* `evaluate (g, lay)` computes all quantitative aesthetic metrics for `lay` with topology from `g`.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val n0 = {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0}, center = Geom2d.pt (5.0, 5.0), shape = GraphShape.Box} val n1 = {node = 1, box = {minX = 30.0, minY = 0.0, maxX = 40.0, maxY = 10.0}, center = Geom2d.pt (35.0, 5.0), shape = GraphShape.Box} val e0 = {edge = 0, segments = [Geom2d.SegLine (Geom2d.pt (10.0, 5.0), Geom2d.pt (30.0, 5.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE} val lay = GraphGeom.makeLayout {nodes = Vector.fromList [n0, n1], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [e0], labels = Vector.fromList []} val m = evaluate (g, lay) in #crossings m = 0 andalso Real.abs (#totalEdgeLength m - 20.0) < 1.0e~9 end` *)
  val evaluate : ('n, 'e) Graph.t * GraphGeom.layout -> t

  (* `evaluateLayout lay` computes purely geometric metrics over `lay` without graph topology (`normalizedStress = 0.0`).

     Example: `#crossings (evaluateLayout GraphGeom.emptyLayout) = 0 andalso Real.== (#symmetryScore (evaluateLayout GraphGeom.emptyLayout), 1.0)` *)
  val evaluateLayout : GraphGeom.layout -> t

  (* `crossings lay` counts pairwise edge-edge intersections across all routed edges in `lay`.

     Example: `crossings GraphGeom.emptyLayout = 0` *)
  val crossings : GraphGeom.layout -> int

  (* `edgeNodeOverlaps (g, lay)` counts `(edge, non-incident node)` pairs where an edge enters a node box interior.

     Example: `edgeNodeOverlaps (Graph.empty Graph.Undirected, GraphGeom.emptyLayout) = 0` *)
  val edgeNodeOverlaps : ('n, 'e) Graph.t * GraphGeom.layout -> int

  (* `nodeOverlapArea lay` computes total pairwise overlap area across all node boxes in `lay`.

     Example: `Real.== (nodeOverlapArea GraphGeom.emptyLayout, 0.0)` *)
  val nodeOverlapArea : GraphGeom.layout -> real

  (* `labelOverlaps lay` counts pairwise overlapping label bounding boxes in `lay`.

     Example: `labelOverlaps GraphGeom.emptyLayout = 0` *)
  val labelOverlaps : GraphGeom.layout -> int

  (* `normalizedStress (g, lay)` computes scale-normalized Kruskal stress energy between `g` and `lay`.

     Example: `Real.== (normalizedStress (Graph.empty Graph.Undirected, GraphGeom.emptyLayout), 0.0)` *)
  val normalizedStress : ('n, 'e) Graph.t * GraphGeom.layout -> real

  (* `minAngularResolutionDeg (g, lay)` returns the smallest angle in degrees between adjacent incident edges at any node.

     Example: `Real.== (minAngularResolutionDeg (Graph.empty Graph.Undirected, GraphGeom.emptyLayout), 180.0)` *)
  val minAngularResolutionDeg : ('n, 'e) Graph.t * GraphGeom.layout -> real

  (* `symmetryScore lay` estimates reflective and central point symmetry of node centers in `[0.0, 1.0]`.

     Example: `Real.== (symmetryScore GraphGeom.emptyLayout, 1.0)` *)
  val symmetryScore : GraphGeom.layout -> real
end
