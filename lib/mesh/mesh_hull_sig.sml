(* Exact 3D convex hull, 3D Bowyer-Watson Delaunay tetrahedralization, 3D alpha
   shapes, minimum bounding spheres, oriented bounding boxes (OBB), and
   GJK/EPA/SAT convex collision queries powered by adaptive-exact `orient3d`
   and `insphere`.

   Area: Graphics *)
signature MESH_HULL =
sig
  (* ---- Types ---- *)

  (* 3D convex hull result pairing outward-oriented `Mesh.t` with input vertex indices. *)
  type convex_hull = {
    mesh : Mesh.t,
    inputVertexIndices : int vector,
    volume : real,
    surfaceArea : real
  }

  (* 3D Delaunay tetrahedralization mesh with positively oriented tetrahedra `(i, j, k, l)`. *)
  type tet_mesh = {
    points : Geom3d.point3 vector,
    tetrahedra : (int * int * int * int) vector,
    boundaryTriangles : (int * int * int) vector
  }

  (* Bounding sphere defined by center and non-negative radius. *)
  type bounding_sphere = {
    center : Geom3d.point3,
    radius : real
  }

  (* Oriented bounding box defined by center, orthonormal local axes, and non-negative half-extents. *)
  type obb = {
    center : Geom3d.point3,
    axisX : Geom3d.vec3,
    axisY : Geom3d.vec3,
    axisZ : Geom3d.vec3,
    halfExtents : Geom3d.vec3
  }

  (* GJK closest-feature distance result between two convex point sets. *)
  type gjk_result = {
    intersecting : bool,
    distance : real,
    pointA : Geom3d.point3,
    pointB : Geom3d.point3
  }

  (* EPA penetration manifold result for two overlapping convex shapes. *)
  type epa_result = {
    penetrationDepth : real,
    normal : Geom3d.vec3,
    contactA : Geom3d.point3,
    contactB : Geom3d.point3
  }

  (* ---- 3D Convex Hull, Delaunay Tetrahedralization, and Alpha Shapes ---- *)

  (* `convexHull pts` computes the exact 3D convex hull of `pts` using QuickHull with `Geom3d.orient3d`.

     Raises: `MeshError.Degenerate` if fewer than 4 non-coplanar points exist. *)
  val convexHull : Geom3d.point3 vector -> convex_hull

  (* `convexHullMesh m` computes the exact 3D convex hull of the vertices of `m`. *)
  val convexHullMesh : Mesh.t -> convex_hull

  (* `delaunay3d pts` computes the exact Bowyer-Watson 3D Delaunay tetrahedralization of `pts`.

     Uses `Geom3d.orient3d` and `Geom3d.insphere` with Simulation-of-Simplicity perturbation for cospherical degeneracies. *)
  val delaunay3d : Geom3d.point3 vector -> tet_mesh

  (* `alphaShape {alpha} pts` extracts the watertight 3D alpha-shape boundary `Mesh.t` from `delaunay3d pts` keeping tetrahedra with circumradius `<= alpha`. *)
  val alphaShape : {alpha : real} -> Geom3d.point3 vector -> Mesh.t

  (* `alphaShapeFromTets {alpha} tets` extracts the boundary `Mesh.t` directly from a precomputed `tet_mesh`. *)
  val alphaShapeFromTets : {alpha : real} -> tet_mesh -> Mesh.t

  (* ---- Bounding volumes ---- *)

  (* `minBoundingSphere seed pts` computes the exact minimum enclosing sphere via randomized Welzl's algorithm.

     Returns `NONE` if `pts` is empty. *)
  val minBoundingSphere : Word64.word -> Geom3d.point3 vector -> bounding_sphere option

  (* `orientedBoundingBox pts` computes a tight oriented bounding box via convex hull + DiTO-14 / PCA refinement.

     Returns `NONE` if `pts` is empty. *)
  val orientedBoundingBox : Geom3d.point3 vector -> obb option

  (* `obbCorners box` returns the 8 world-space corner points of `box`. *)
  val obbCorners : obb -> Geom3d.point3 vector

  (* `obbToMesh box` converts `box` into a watertight 12-triangle `Mesh.t`. *)
  val obbToMesh : obb -> Mesh.t

  (* ---- GJK / EPA / SAT convex collision detection ---- *)

  (* `gjkDistance cfg` computes exact Euclidean distance and closest witness points between convex point sets `vertsA` (transformed by `xformA`) and `vertsB` (`xformB`). *)
  val gjkDistance : {
    vertsA : Geom3d.point3 vector,
    xformA : Geom3d.mat4,
    vertsB : Geom3d.point3 vector,
    xformB : Geom3d.mat4
  } -> gjk_result

  (* `gjkEpa cfg` runs GJK followed by Expanding Polytope Algorithm (EPA) returning `SOME epa_result` when intersecting, or `NONE` when disjoint. *)
  val gjkEpa : {
    vertsA : Geom3d.point3 vector,
    xformA : Geom3d.mat4,
    vertsB : Geom3d.point3 vector,
    xformB : Geom3d.mat4
  } -> epa_result option

  (* `satBoxTriangle (box, (a, b, c))` performs exact Akenine-Moeller 13-axis Separating Axis Theorem overlap test between `box` and triangle `(a, b, c)`. *)
  val satBoxTriangle : Geom3d.box3 * (Geom3d.point3 * Geom3d.point3 * Geom3d.point3) -> bool

  (* `satObbObb (a, b)` performs the exact 15-axis Separating Axis Theorem overlap test between two OBBs. *)
  val satObbObb : obb * obb -> bool
end
