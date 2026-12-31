(* 2D FEM-quality mesh generation, Constrained Delaunay Triangulation (CDT),
   Ruppert/Chew refinement, Advancing-Front triangulation, smoothing,
   Riemannian anisotropic metric adaptation, P1/P2 CSR sparsity extraction,
   mesh joining/transforms, and quality inspection.

   Area: Graphics

   Equivalents: NAG Mark 31.1 D06 `d06aa`, `d06ab`, `d06ac`, `d06ba`, `d06ca`,
   `d06cb`, `d06db`. *)
signature GEOM2D_FEM_MESH =
sig
  (* ---- Types ---- *)

  (* Spatially varying target edge length function `h(x, y) > 0`. *)
  type sizing_fn = Geom2d.point -> real

  (* Symmetric positive-definite 2x2 Riemannian metric tensor `[[m11, m12], [m12, m22]]`. *)
  type metric2 = {m11 : real, m12 : real, m22 : real}

  (* Spatially varying 2x2 Riemannian metric tensor field `M(x, y)`. *)
  type metric_fn = Geom2d.point -> metric2

  (* Closed 2D domain boundary loop described by polygon vertices, path segments, or a parametric curve. *)
  datatype curve_boundary =
      PolyLoop of Geom2d.point vector                                  (* Closed piecewise-linear polygon vertices. *)
    | SegmentLoop of Geom2d.segment vector                             (* Closed loop of connected `Geom2d.segment` curves. *)
    | ParametricLoop of {eval : real -> Geom2d.point, t0 : real, t1 : real} (* Closed parametric curve on `[t0, t1]`. *)

  (* Configuration for adaptive boundary discretization (`d06ba`). *)
  type boundary_config = {
    exterior : curve_boundary,
    holes : curve_boundary list,
    sizing : sizing_fn,
    minEdgeLength : real option,
    maxEdgeLength : real option,
    exteriorMarker : int,
    holeMarkers : int list,
    maxVertices : int
  }

  (* Planar Straight-Line Graph (PSLG) with vertices, constrained segments, markers, and hole seeds. *)
  type pslg = {
    points : Geom2d.point vector,
    segments : (int * int) vector,
    segmentMarkers : int vector,
    pointMarkers : int vector,
    holes : Geom2d.point vector
  }

  (* 2D FEM triangular mesh with CCW triangles, directed boundary edges, and per-vertex markers. *)
  type fem_mesh = {
    points : Geom2d.point vector,
    triangles : (int * int * int) vector,
    boundaryEdges : (int * int * int) vector,
    pointMarkers : int vector
  }

  (* Configuration for Ruppert/Chew 2D Constrained Delaunay quality refinement (`d06ab`). *)
  type refine_options = {
    minAngleDeg : real,
    maxArea : real option,
    sizing : sizing_fn option,
    maxVertices : int,
    maxTriangles : int,
    allowBoundarySplit : bool
  }

  (* Configuration for Advancing-Front 2D triangular mesh generation (`d06ac`). *)
  type advancing_front_options = {
    sizing : sizing_fn,
    maxVertices : int,
    maxTriangles : int,
    smoothIterations : int,
    minQualityRatio : real
  }

  (* Interior vertex smoothing algorithm for 2D triangular meshes (`d06ca`). *)
  datatype smooth_method =
      Barycentric    (* Uniform umbrella averaging with positive-orientation backtracking guard. *)
    | SmartLaplacian (* Area-weighted Laplacian accepting moves only when local min-angle does not degrade. *)
    | AngleOpt       (* Local direct-search optimization maximizing the minimum incident triangle angle. *)

  (* Configuration for inversion-free 2D interior vertex smoothing (`d06ca`). *)
  type smooth_options = {
    method : smooth_method,
    iterations : int,
    relaxation : real,
    freezeBoundary : bool
  }

  (* Configuration for Riemannian anisotropic metric-tensor 2D mesh adaptation. *)
  type adapt_options = {
    metric : metric_fn,
    iterations : int,
    minEdgeMetricLen : real,
    maxEdgeMetricLen : real,
    maxVertices : int,
    maxTriangles : int,
    allowBoundarySplit : bool
  }

  (* Lagrange finite-element polynomial order for CSR sparsity extraction (`d06cb`). *)
  datatype fem_element_order =
      P1 (* Linear 3-node Lagrange triangles with 1 node per mesh vertex. *)
    | P2 (* Quadratic 6-node Lagrange triangles with 1 node per vertex and per unique mesh edge. *)

  (* Symmetric Compressed Sparse Row (CSR) node-to-node sparsity pattern (`d06cb`). *)
  type sparsity_pattern = {
    numNodes : int,
    rowPtr : int vector,
    colInd : int vector,
    nnz : int
  }

  (* Topological, geometric, and Constrained Delaunay quality report for a 2D `fem_mesh`. *)
  type quality_report = {
    numVertices : int,
    numEdges : int,
    numTriangles : int,
    numBoundaryEdges : int,
    eulerCharacteristic : int,
    totalArea : real,
    minArea : real,
    maxArea : real,
    minAngleDeg : real,
    maxAngleDeg : real,
    minAspectRatio : real,
    maxAspectRatio : real,
    meanQuality : real,
    invertedTriangles : int,
    delaunayViolations : int,
    allPositiveOrientation : bool,
    isConstrainedDelaunay : bool
  }

  (* ---- Default configurations and PSLG helpers ---- *)

  (* Default Ruppert/Chew refinement options targeting 28-degree minimum angles. *)
  val defaultRefineOptions : refine_options

  (* `defaultAdvancingFrontOptions sizing` returns Advancing-Front options using sizing function `sizing`. *)
  val defaultAdvancingFrontOptions : sizing_fn -> advancing_front_options

  (* Default inversion-free smart-Laplacian smoothing options. *)
  val defaultSmoothOptions : smooth_options

  (* `defaultAdaptOptions metric` returns anisotropic metric adaptation options using tensor field `metric`. *)
  val defaultAdaptOptions : metric_fn -> adapt_options

  (* `pslgFromPolygon poly` builds a validated, properly oriented `pslg` from `poly`.

     Orients the exterior ring counter-clockwise, each hole ring clockwise, computes an
     interior seed point per hole, and rejects self-intersecting boundaries.

     Raises: `Geom2dError.Error` with `Geom2dError.NonFiniteInput`, `Geom2dError.DegenerateGeometry`, or `Geom2dError.NonSimplePolygon`. *)
  val pslgFromPolygon : Geom2dMesh.polygon_with_holes -> pslg

  (* ---- Boundary discretization and mesh generation ---- *)

  (* `discretizeBoundary cfg` samples exterior and hole boundary curves under `cfg` into a validated `pslg`.

     Integrates `1 / h(x, y)` along piecewise-linear, `Geom2d.segment`, or parametric
     loops, normalizes exterior CCW and hole CW orientations, and computes exact hole
     seed points.

     Raises: `Geom2dError.Error` with `Geom2dError.InvalidInput`, `Geom2dError.NonFiniteInput`, `Geom2dError.DegenerateGeometry`, `Geom2dError.NonSimplePolygon`, or `Geom2dError.LimitExceeded`.

     Equivalents: NAG Mark 31.1 `d06ba`. *)
  val discretizeBoundary : boundary_config -> pslg

  (* `constrainedDelaunay pslg` computes the exact 2D Constrained Delaunay Triangulation of `pslg`.

     Recovers every constrained segment via exact `Geom2dMesh.orient2d`/`Geom2dMesh.incircle`
     cavity re-triangulation, classifies interior vs exterior and hole regions by flood
     fill and exact parity, and rejects self-intersecting boundaries.

     Raises: `Geom2dError.Error` with `Geom2dError.InvalidInput`, `Geom2dError.NonFiniteInput`, `Geom2dError.DegenerateGeometry`, or `Geom2dError.NonSimplePolygon`.

     Equivalents: NAG Mark 31.1 `d06aa`, `d06ab`. *)
  val constrainedDelaunay : pslg -> fem_mesh

  (* `refineRuppert opts pslg` generates a quality-refined 2D CDT of `pslg` via Ruppert/Chew refinement.

     Splits encroached constrained subsegments and inserts circumcenters of skinny or
     oversized triangles until minimum angle, `maxArea`, and `sizing` targets hold
     within `maxVertices` and `maxTriangles`. Caps effective minimum angle at 33
     degrees and rejects thresholds above 34 degrees.

     Raises: `Geom2dError.Error` with `Geom2dError.InvalidInput`, `Geom2dError.NonFiniteInput`, `Geom2dError.DegenerateGeometry`, `Geom2dError.NonSimplePolygon`, or `Geom2dError.LimitExceeded`.

     Equivalents: NAG Mark 31.1 `d06ab`. *)
  val refineRuppert : refine_options -> pslg -> fem_mesh

  (* `refineExistingRuppert opts mesh` refines an existing 2D `fem_mesh` via Ruppert/Chew refinement.

     Preserves existing interior vertices and boundary markers while splitting encroached
     boundary subsegments and skinny or oversized triangles.

     Raises: `Geom2dError.Error` with `Geom2dError.InvalidInput`, `Geom2dError.NonFiniteInput`, `Geom2dError.DegenerateGeometry`, `Geom2dError.NonSimplePolygon`, or `Geom2dError.LimitExceeded`.

     Equivalents: NAG Mark 31.1 `d06ab`. *)
  val refineExistingRuppert : refine_options -> fem_mesh -> fem_mesh

  (* `advancingFront opts pslg` generates a 2D triangular mesh of `pslg` by the Advancing-Front method.

     Advances the shortest active front edge via ideal equilateral candidate placement,
     exact non-intersection and angular-sector checks, front merging, and optional
     inversion-free post-smoothing.

     Raises: `Geom2dError.Error` with `Geom2dError.InvalidInput`, `Geom2dError.NonFiniteInput`, `Geom2dError.DegenerateGeometry`, `Geom2dError.NonSimplePolygon`, or `Geom2dError.LimitExceeded`.

     Equivalents: NAG Mark 31.1 `d06ac`. *)
  val advancingFront : advancing_front_options -> pslg -> fem_mesh

  (* ---- Smoothing, adaptation, sparsity, transforms, and quality ---- *)

  (* `smoothMesh opts mesh` smooths interior vertices of `mesh` while guaranteeing zero inverted triangles.

     Supports `Barycentric`, `SmartLaplacian`, and `AngleOpt` smoothing with exact
     `Geom2dMesh.orient2d` backtracking guards on every vertex move.

     Raises: `Geom2dError.Error` with `Geom2dError.InvalidInput`, `Geom2dError.NonFiniteInput`, or `Geom2dError.DegenerateGeometry`.

     Equivalents: NAG Mark 31.1 `d06ca`. *)
  val smoothMesh : smooth_options -> fem_mesh -> fem_mesh

  (* `adaptMetric opts mesh` adapts `mesh` to a Riemannian anisotropic metric tensor field.

     Applies iterative metric-driven edge splits, topology-preserving edge collapses,
     anisotropic quality edge flips, and inversion-free metric vertex smoothing.

     Raises: `Geom2dError.Error` with `Geom2dError.InvalidInput`, `Geom2dError.NonFiniteInput`, `Geom2dError.DegenerateGeometry`, or `Geom2dError.LimitExceeded`. *)
  val adaptMetric : adapt_options -> fem_mesh -> fem_mesh

  (* `femSparsityPattern order mesh` builds the exact symmetric CSR node-to-node sparsity pattern of `mesh`.

     Produces strictly sorted column indices per row for `P1` (vertex DOFs) or `P2`
     (vertex plus edge-midpoint DOFs) Lagrange finite elements.

     Raises: `Geom2dError.Error` with `Geom2dError.InvalidInput` if any triangle index is out of range.

     Equivalents: NAG Mark 31.1 `d06cb`. *)
  val femSparsityPattern : fem_element_order -> fem_mesh -> sparsity_pattern

  (* `joinMeshes {tolerance} (m1, m2)` welds `m1` and `m2` conformally along matching boundary vertices.

     Merges vertices within `tolerance`, cancels opposite-oriented shared interface
     boundary edges, updates vertex markers, and rejects non-manifold overlaps.

     Raises: `Geom2dError.Error` with `Geom2dError.InvalidInput`, `Geom2dError.NonFiniteInput`, `Geom2dError.DegenerateGeometry`, or `Geom2dError.NonSimplePolygon`.

     Equivalents: NAG Mark 31.1 `d06db`. *)
  val joinMeshes : {tolerance : real} -> fem_mesh * fem_mesh -> fem_mesh

  (* `transformMesh mat mesh` applies invertible affine transform `mat` to `mesh`.

     Flips triangle and boundary-edge orientations automatically when `Geom2d.det mat < 0.0`
     so positive counter-clockwise orientation is preserved.

     Raises: `Geom2dError.Error` with `Geom2dError.NonFiniteInput` or `Geom2dError.DegenerateGeometry`.

     Equivalents: NAG Mark 31.1 `d06db`. *)
  val transformMesh : Geom2d.matrix -> fem_mesh -> fem_mesh

  (* `meshQuality mesh` computes angles, aspect ratios, Euler characteristic, and CDT checks for `mesh`.

     Checks exact `Geom2dMesh.orient2d` positivity for every triangle and exact
     `Geom2dMesh.incircle` legality across every interior unconstrained edge.

     Raises: `Geom2dError.Error` with `Geom2dError.InvalidInput` or `Geom2dError.NonFiniteInput`. *)
  val meshQuality : fem_mesh -> quality_report
end
