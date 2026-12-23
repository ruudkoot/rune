(* 3D point-cloud containers, PCA normal estimation with MST consistent orientation,
   voxel/outlier filtering, Ball-Pivoting and Screened Poisson surface reconstruction,
   and Point-to-Point / Point-to-Plane Iterative Closest Point (ICP) registration.

   Area: Graphics *)
signature MESH_POINT_CLOUD =
sig
  (* ---- Types ---- *)

  (* Immutable 3D point cloud backed by unboxed flat `RealVector.vector` arrays. *)
  type t

  (* Construction record for a point cloud with optional normals, RGBA colors, intensities, and custom fields. *)
  type raw_cloud = {
    positions : RealVector.vector,
    normals : RealVector.vector option,
    colors : RealVector.vector option,
    intensities : RealVector.vector option,
    customAttrs : (string * Mesh.custom_attr) list
  }

  (* ICP objective variant. *)
  datatype icp_metric =
      PointToPoint (* Closed-form Horn/Kabsch rigid step via `Geom3d.kabschAlign`. *)
    | PointToPlane (* Linearized point-to-plane 6x6 Gauss-Newton step (requires target normals). *)

  (* Configuration for rigid ICP alignment. *)
  type icp_options = {
    metric : icp_metric,
    maxIterations : int,
    tolerance : real,
    maxCorrespondenceDist : real option,
    trimFraction : real,
    initialTransform : Geom3d.mat4
  }

  (* Outcome of rigid ICP point-cloud registration. *)
  type icp_result = {
    transform : Geom3d.mat4,
    rmse : real,
    inlierCount : int,
    iterations : int,
    converged : bool
  }

  (* ---- Construction, access, and filtering ---- *)

  (* Empty point cloud with zero points. *)
  val empty : t

  (* `fromRaw raw` validates finite coordinates and consistent channel lengths.

     Raises: `MeshError.MeshError` with `Degenerate` or `InvalidAttribute` on invalid data. *)
  val fromRaw : raw_cloud -> t

  (* `toRaw pc` returns the underlying flat buffers of `pc`. *)
  val toRaw : t -> raw_cloud

  (* `fromPoints pts` constructs a point cloud from `Geom3d.point3 vector`. *)
  val fromPoints : Geom3d.point3 vector -> t

  (* `fromMeshVertices m` extracts the vertices (and normals/colors if present) of `m` as a point cloud. *)
  val fromMeshVertices : Mesh.t -> t

  (* `sampleMeshSurface {count, seed} m` draws `count` area-weighted uniform random points with interpolated normals from `m`.

     Raises: `MeshError.MeshError` with `Degenerate` if `count < 0` or `m` has zero total surface area when `count > 0`. *)
  val sampleMeshSurface : {count : int, seed : Word64.word} -> Mesh.t -> t

  (* `pointCount pc` returns the number of points in `pc`. *)
  val pointCount : t -> int

  (* `pointAt (pc, i)` returns point `i` as a `Geom3d.point3`.

     Raises: `MeshError.MeshError` with `InvalidIndex` if `i` is out of bounds. *)
  val pointAt : t * int -> Geom3d.point3

  (* `bounds pc` returns the tight `Geom3d.bbox3` enclosing `pc`. *)
  val bounds : t -> Geom3d.bbox3

  (* `transform (xform, pc)` transforms positions and normals (if present) by `xform`. *)
  val transform : Geom3d.mat4 * t -> t

  (* `voxelDownsample {voxelSize} pc` merges points inside each cubic voxel cell of side `voxelSize` by centroid averaging.

     Raises: `MeshError.MeshError` with `Degenerate` if `voxelSize <= 0.0` or non-finite. *)
  val voxelDownsample : {voxelSize : real} -> t -> t

  (* `statisticalOutlierRemoval {kNeighbors, stdRatio} pc` drops points whose mean k-NN distance exceeds `mean + stdRatio * stddev`.

     Raises: `MeshError.MeshError` with `Degenerate` if `kNeighbors < 1` or `stdRatio` is negative or non-finite. *)
  val statisticalOutlierRemoval : {kNeighbors : int, stdRatio : real} -> t -> t

  (* `radiusOutlierRemoval {radius, minNeighbors} pc` drops points with fewer than `minNeighbors` neighbors inside `radius`.

     Raises: `MeshError.MeshError` with `Degenerate` if `radius < 0.0`, non-finite, or `minNeighbors < 0`. *)
  val radiusOutlierRemoval : {radius : real, minNeighbors : int} -> t -> t

  (* ---- Normal estimation, surface reconstruction, and ICP registration ---- *)

  (* `estimateNormals {kNeighbors, orientMst} pc` estimates unit normals via k-NN PCA and optionally orients them via Hoppe's MST.

     Raises: `MeshError.MeshError` with `Degenerate` if `kNeighbors < 3`. *)
  val estimateNormals : {kNeighbors : int, orientMst : bool} -> t -> t

  (* `ballPivoting {radii, maxAngleRad} pc` reconstructs a triangle `Mesh.t` via Bernardini et al. (1999) multi-radius Ball-Pivoting.

     Requires `normals` on `pc`; raises `MeshError.MeshError` with `InvalidAttribute` if absent or `Degenerate` on invalid parameters. *)
  val ballPivoting : {radii : real list, maxAngleRad : real} -> t -> Mesh.t

  (* `screenedPoisson cfg pc` reconstructs a watertight `Mesh.t` via Kazhdan & Hoppe (2013) Screened Poisson reconstruction.

     Solves the screened Poisson system over `lib/sparse` and extracts the surface with `MeshImplicit.marchingCubes`, optionally trimming low-density faces.
     Raises: `MeshError.MeshError` with `InvalidAttribute` if normals are absent or `LimitExceeded` if grid cells exceed `limits`. *)
  val screenedPoisson : {
    limits : MeshLimits.limits,
    depth : int,
    pointWeight : real,
    samplesPerNode : real,
    isoTrimDensity : real option
  } -> t -> Mesh.t

  (* `icp opts {source, target}` rigidly registers `source` onto `target` via iterative closest-point minimization.

     Raises: `MeshError.MeshError` with `InvalidAttribute` if `PointToPlane` is selected without target normals. *)
  val icp : icp_options -> {source : t, target : t} -> icp_result
end
