(* 3D tetrahedral mesh quality metrics, sliver detection, inversion-free
   interior vertex smoothing, and Chew/Si-style 3D Delaunay circumcenter
   Steiner refinement over `MeshHull.tet_mesh`.

   Area: Graphics

   Equivalents: NAG Mark 31.1 `D06`; TetGen `tetrahedralize`. *)
signature MESH_TET_QUALITY =
sig
  (* ---- Types ---- *)

  (* Geometric quality metrics for a single 3D tetrahedron. *)
  type tet_metrics = {
    volume : real,
    circumradius : real,
    inradius : real,
    minEdgeLength : real,
    maxEdgeLength : real,
    radiusEdgeRatio : real,
    aspectRatio : real,
    minDihedralDeg : real,
    maxDihedralDeg : real,
    isSliver : bool
  }

  (* Aggregate quality, orientation, sliver, and Delaunay report for a `MeshHull.tet_mesh`. *)
  type quality_report = {
    numVertices : int,
    numTetrahedra : int,
    numBoundaryTriangles : int,
    totalVolume : real,
    minVolume : real,
    maxVolume : real,
    minRadiusEdgeRatio : real,
    maxRadiusEdgeRatio : real,
    meanRadiusEdgeRatio : real,
    minAspectRatio : real,
    maxAspectRatio : real,
    minDihedralDeg : real,
    maxDihedralDeg : real,
    invertedCount : int,
    sliverCount : int,
    sliverIndices : int vector,
    allPositiveOrientation : bool,
    isDelaunay : bool
  }

  (* Interior vertex smoothing algorithm for 3D tetrahedral meshes. *)
  datatype smooth_mode =
      Laplacian      (* Uniform 1-ring neighbor averaging with positive-volume backtracking guard. *)
    | SmartLaplacian (* Neighbor averaging accepting moves only when local worst dihedral angle improves. *)
    | SliverOpt      (* Local direct-search optimization maximizing the minimum dihedral angle in each vertex star. *)

  (* Configuration for inversion-free 3D interior vertex smoothing. *)
  type smooth_options = {
    mode : smooth_mode,
    iterations : int,
    relaxation : real,
    freezeBoundary : bool
  }

  (* Configuration for Chew/Si-style 3D Delaunay circumcenter Steiner refinement. *)
  type refine3d_options = {
    maxRadiusEdgeRatio : real,
    maxVolume : real option,
    maxEdgeLength : real option,
    minDihedralDeg : real option,
    maxVertices : int,
    maxTetrahedra : int,
    smoothIterations : int
  }

  (* ---- Defaults and quality inspection ---- *)

  (* Default 3D smart-Laplacian smoothing options freezing boundary vertices. *)
  val defaultSmoothOptions : smooth_options

  (* Default Chew/Si 3D Delaunay refinement options (`maxRadiusEdgeRatio = 2.0`). *)
  val defaultRefine3dOptions : refine3d_options

  (* `tetMetrics {sliverDihedralDeg} (a, b, c, d)` computes volume, circumradius, radius-edge ratio, dihedral angles, and sliver status.

     Raises: `MeshError.Error` with `MeshError.Degenerate` if coordinates or `sliverDihedralDeg` are non-finite or `sliverDihedralDeg` is outside `[0.0, 70.0]`. *)
  val tetMetrics : {sliverDihedralDeg : real} -> (Geom3d.point3 * Geom3d.point3 * Geom3d.point3 * Geom3d.point3) -> tet_metrics

  (* `meshQuality {sliverDihedralDeg, checkDelaunay} mesh` computes aggregate 3D tetrahedral quality metrics for `mesh`.

     Evaluates exact `Geom3d.orient3d` positivity on every tetrahedron, detects slivers
     below `sliverDihedralDeg` (or above `180 - sliverDihedralDeg`), and optionally
     verifies the exact `Geom3d.insphere` empty-circumsphere condition when `checkDelaunay`
     is `true`.

     Raises: `MeshError.Error` with `MeshError.Degenerate` or `MeshError.InvalidIndex`. *)
  val meshQuality : {sliverDihedralDeg : real, checkDelaunay : bool} -> MeshHull.tet_mesh -> quality_report

  (* `detectSlivers {minDihedralDeg, maxDihedralDeg} mesh` returns indices of all degenerate or sliver tetrahedra in `mesh`.

     Raises: `MeshError.Error` with `MeshError.Degenerate` or `MeshError.InvalidIndex`. *)
  val detectSlivers : {minDihedralDeg : real, maxDihedralDeg : real} -> MeshHull.tet_mesh -> int vector

  (* ---- 3D smoothing and Chew/Si Delaunay refinement ---- *)

  (* `smoothTetMesh opts mesh` smooths interior vertices of `mesh` while guaranteeing zero inverted tetrahedra.

     Verifies strict `Geom3d.orient3d > 0.0` for every incident tetrahedron via
     backtracking line search and preserves boundary vertices when `freezeBoundary` is `true`.

     Raises: `MeshError.Error` with `MeshError.Degenerate` or `MeshError.InvalidIndex`. *)
  val smoothTetMesh : smooth_options -> MeshHull.tet_mesh -> MeshHull.tet_mesh

  (* `refineDelaunay3d opts mesh` refines `mesh` via Chew/Si-style 3D Delaunay circumcenter Steiner insertion.

     Splits encroached boundary edges and faces and inserts circumcenters of high
     radius-edge or oversized tetrahedra over `MeshHull.delaunay3d` until targets hold,
     followed by optional sliver-optimizing smoothing when `smoothIterations > 0`.

     Raises: `MeshError.Error` with `MeshError.Degenerate`, `MeshError.InvalidIndex`, or `MeshError.LimitExceeded`. *)
  val refineDelaunay3d : refine3d_options -> MeshHull.tet_mesh -> MeshHull.tet_mesh
end
