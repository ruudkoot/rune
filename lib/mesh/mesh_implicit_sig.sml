(* Volumetric signed-distance grids, analytical SDF combinators, mesh-to-SDF
   voxelization, topologically consistent Chernyaev/Lewiner Marching Cubes 33,
   sharp-feature QEF Dual Contouring, and greedy binary voxel meshing.

   Area: Graphics *)
signature MESH_IMPLICIT =
sig
  (* ---- Types ---- *)

  (* Regular 3D scalar field grid stored flat in X-major order `x + nx * (y + ny * z)`. *)
  type sdf_grid = {
    bounds : Geom3d.box3,
    nx : int,
    ny : int,
    nz : int,
    values : RealVector.vector
  }

  (* Binary 3D occupancy grid stored flat in X-major order. *)
  type voxel_grid = {
    bounds : Geom3d.box3,
    nx : int,
    ny : int,
    nz : int,
    occupied : Word8Vector.vector
  }

  (* Affine or triclinic 3D scalar field grid stored flat in X-major order `x + nx * (y + ny * z)`.

     Uses grid origin `origin` and basis vectors `axes = (ax, ay, az)`. *)
  type affine_sdf_grid = {
    counts : int * int * int,
    origin : Geom3d.vec3,
    axes : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3,
    values : RealVector.vector,
    limits : MeshLimits.limits
  }

  (* ---- Analytical SDF primitives and CSG combinators ---- *)

  (* `sdfSphere {center, radius} p` evaluates the exact signed distance from `p` to the sphere. *)
  val sdfSphere : {center : Geom3d.point3, radius : real} -> Geom3d.point3 -> real

  (* `sdfBox {center, halfExtents} p` evaluates the exact signed distance from `p` to an axis-aligned box. *)
  val sdfBox : {center : Geom3d.point3, halfExtents : Geom3d.vec3} -> Geom3d.point3 -> real

  (* `sdfTorus {center, majorRadius, minorRadius} p` evaluates the exact signed distance to an XZ torus. *)
  val sdfTorus : {center : Geom3d.point3, majorRadius : real, minorRadius : real} -> Geom3d.point3 -> real

  (* `sdfCapsule {a, b, radius} p` evaluates the exact signed distance to capsule segment `(a, b)` of `radius`. *)
  val sdfCapsule : {a : Geom3d.point3, b : Geom3d.point3, radius : real} -> Geom3d.point3 -> real

  (* `sdfUnion (f, g) p` returns `Real.min (f p, g p)`. *)
  val sdfUnion : (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real

  (* `sdfIntersect (f, g) p` returns `Real.max (f p, g p)`. *)
  val sdfIntersect : (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real

  (* `sdfDiff (f, g) p` returns `Real.max (f p, ~(g p))`. *)
  val sdfDiff : (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real

  (* `sdfSmoothUnion k (f, g) p` evaluates polynomial smooth-minimum union with blend radius `k > 0`. *)
  val sdfSmoothUnion : real -> (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real

  (* `sdfSmoothIntersect k (f, g) p` evaluates smooth-maximum intersection with blend radius `k > 0`. *)
  val sdfSmoothIntersect : real -> (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real

  (* `sdfSmoothDiff k (f, g) p` evaluates smooth difference with blend radius `k > 0`. *)
  val sdfSmoothDiff : real -> (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real

  (* ---- Grid sampling, interpolation, and mesh voxelization ---- *)

  (* `sampleSdf cfg f` evaluates `f` at every vertex of an `(nx, ny, nz)` regular grid over `bounds`, enforcing `limits`. *)
  val sampleSdf : {
    limits : MeshLimits.limits,
    bounds : Geom3d.box3,
    nx : int,
    ny : int,
    nz : int
  } -> (Geom3d.point3 -> real) -> sdf_grid

  (* `evalGrid (grid, p)` trilinearly interpolates `grid` at `p` (clamping to grid bounds). *)
  val evalGrid : sdf_grid * Geom3d.point3 -> real

  (* `gradGrid (grid, p)` estimates the central-difference gradient of `grid` at `p`. *)
  val gradGrid : sdf_grid * Geom3d.point3 -> Geom3d.vec3

  (* `meshToSdf cfg bvh` computes an exact signed-distance grid of `bvh` over `bounds` (padded automatically when `NONE`). *)
  val meshToSdf : {
    limits : MeshLimits.limits,
    resolution : int,
    padding : real,
    bounds : Geom3d.box3 option
  } -> MeshBvh.t -> sdf_grid

  (* `voxelize cfg m` rasterizes `m` into a binary solid or surface `voxel_grid`. *)
  val voxelize : {
    limits : MeshLimits.limits,
    resolution : int,
    solid : bool
  } -> Mesh.t -> voxel_grid

  (* `voxelGridToMesh vg` converts occupied voxels of `vg` into a greedy-merged outward-oriented `Mesh.t`. *)
  val voxelGridToMesh : voxel_grid -> Mesh.t

  (* ---- Surface extraction (Marching Cubes 33 and Dual Contouring) ---- *)

  (* `marchingCubes {isoLevel} grid` extracts a topologically consistent crack-free manifold isosurface `Mesh.t` via Chernyaev/Lewiner Marching Cubes 33. *)
  val marchingCubes : {isoLevel : real} -> sdf_grid -> Mesh.t

  (* `marchingCubesAffine {isoLevel} grid` extracts a manifold isosurface `Mesh.t` from an affine or triclinic `affine_sdf_grid`.

     Uses Chernyaev/Lewiner Marching Cubes 33 with outward orientation for negative-determinant bases.

     Raises: `MeshError.MeshError` with `LimitExceeded`, `Degenerate`, or `InvalidAttribute` on invalid limits, non-finite/singular axes, or mismatched value counts. *)
  val marchingCubesAffine : {isoLevel : real} -> affine_sdf_grid -> Mesh.t

  (* `dualContouring cfg` extracts a sharp-feature-preserving surface `Mesh.t` via Ju et al. (2002) QEF Dual Contouring solved by `Geom3d.svd3x3`. *)
  val dualContouring : {
    limits : MeshLimits.limits,
    bounds : Geom3d.box3,
    nx : int,
    ny : int,
    nz : int,
    isoLevel : real,
    svdThreshold : real,
    evalValue : Geom3d.point3 -> real,
    evalNormal : Geom3d.point3 -> Geom3d.vec3
  } -> Mesh.t

  (* `dualContouringGrid {isoLevel, svdThreshold} grid` runs Dual Contouring directly on a sampled `sdf_grid` using grid-interpolated gradients. *)
  val dualContouringGrid : {isoLevel : real, svdThreshold : real} -> sdf_grid -> Mesh.t
end
