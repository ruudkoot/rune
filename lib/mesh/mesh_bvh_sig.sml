(* Surface Area Heuristic (SAH) and Morton LBVH Bounding Volume Hierarchy for
   watertight ray-triangle intersection, closest-point queries, generalized
   winding-number signed distance, frustum culling, and BVH-vs-BVH overlap.

   Area: Graphics *)
signature MESH_BVH =
sig
  (* ---- Types ---- *)

  (* An immutable cache-friendly flat-array BVH over a triangle `Mesh.t`. *)
  type t

  (* BVH construction strategy. *)
  datatype build_mode =
      BinnedSah of {buckets : int, maxLeafSize : int} (* High-quality binned Surface Area Heuristic builder. *)
    | LbvhMorton of {maxLeafSize : int}               (* Fast 30-bit Morton Z-order linear BVH builder. *)

  (* Diagnostic statistics of a compiled BVH tree. *)
  type bvh_stats = {
    triangleCount : int,
    nodeCount : int,
    leafCount : int,
    maxDepth : int,
    sahCost : real
  }

  (* Detailed watertight ray-triangle intersection hit record. *)
  type ray_hit = {
    triIndex : int,
    t : real,
    u : real,
    v : real,
    point : Geom3d.point3,
    geometricNormal : Geom3d.vec3,
    shadingNormal : Geom3d.vec3,
    frontFace : bool
  }

  (* Detailed closest-point query result on a triangle mesh. *)
  type closest_hit = {
    triIndex : int,
    point : Geom3d.point3,
    bary : real * real * real,
    dist : real,
    normal : Geom3d.vec3
  }

  (* ---- Construction and inspection ---- *)

  (* Default binned SAH build configuration (`buckets = 16`, `maxLeafSize = 4`). *)
  val defaultMode : build_mode

  (* `build mode m` constructs a BVH over triangle mesh `m` using `mode`. *)
  val build : build_mode -> Mesh.t -> t

  (* `buildWithLimits limits mode m` constructs a BVH enforcing `MeshLimits.limits`. *)
  val buildWithLimits : MeshLimits.limits -> build_mode -> Mesh.t -> t

  (* `mesh bvh` returns the underlying `Mesh.t` indexed by `bvh`. *)
  val mesh : t -> Mesh.t

  (* `bounds bvh` returns the root `Geom3d.bbox3` of `bvh`. *)
  val bounds : t -> Geom3d.bbox3

  (* `stats bvh` returns node, leaf, depth, and SAH cost metrics of `bvh`. *)
  val stats : t -> bvh_stats

  (* `nodeBoxes {maxDepth} bvh` returns `(depth, box3)` pairs up to `maxDepth` for diagnostic visualization. *)
  val nodeBoxes : {maxDepth : int} -> t -> (int * Geom3d.box3) list

  (* ---- Watertight ray queries ---- *)

  (* `rayCast cfg bvh` returns the nearest watertight ray-triangle hit within `[tMin, tMax]`, or `NONE`. *)
  val rayCast : {
    ray : Geom3d.ray3,
    tMin : real,
    tMax : real,
    cullBackface : bool
  } -> t -> ray_hit option

  (* `rayAnyHit cfg bvh` tests whether any triangle intersects `ray` within `[tMin, tMax]` with early termination. *)
  val rayAnyHit : {
    ray : Geom3d.ray3,
    tMin : real,
    tMax : real,
    cullBackface : bool
  } -> t -> bool

  (* `rayAllHits cfg bvh` returns all ray-triangle intersections within `[tMin, tMax]`, sorted by ascending `t`. *)
  val rayAllHits : {
    ray : Geom3d.ray3,
    tMin : real,
    tMax : real,
    cullBackface : bool
  } -> t -> ray_hit list

  (* ---- Distance, generalized winding number, and signed distance ---- *)

  (* `closestPoint (bvh, p)` finds the globally closest point on the mesh surface to `p`, or `NONE` if empty. *)
  val closestPoint : t * Geom3d.point3 -> closest_hit option

  (* `closestPointWithin (bvh, p, maxDist)` finds the closest point within `maxDist`, pruning distant branches. *)
  val closestPointWithin : t * Geom3d.point3 * real -> closest_hit option

  (* `windingNumber (bvh, p)` evaluates the exact Jacobson et al. (2013) solid-angle generalized winding number at `p`.

     Equals `+1.0` inside a watertight outward-oriented solid, `0.0` outside, and degrades gracefully on open/noisy meshes. *)
  val windingNumber : t * Geom3d.point3 -> real

  (* `signedDistance (bvh, p)` computes signed distance (negative inside, positive outside) using closest point + generalized winding number. *)
  val signedDistance : t * Geom3d.point3 -> real

  (* `pointInMesh (bvh, p)` returns `true` iff `windingNumber (bvh, p) >= 0.5`. *)
  val pointInMesh : t * Geom3d.point3 -> bool

  (* ---- Spatial range queries and triangle-triangle overlap ---- *)

  (* `queryBox (bvh, box)` returns sorted indices of all triangles whose bounding boxes overlap `box`. *)
  val queryBox : t * Geom3d.box3 -> int list

  (* `querySphere (bvh, center, radius)` returns indices of all triangles within `radius` of `center`. *)
  val querySphere : t * Geom3d.point3 * real -> int list

  (* `queryFrustum (bvh, viewProj)` returns indices of triangles whose bounds intersect the 6 homogeneous frustum planes of `viewProj`. *)
  val queryFrustum : t * Geom3d.mat4 -> int list

  (* `intersectBvh {bvhA, bvhB, bToA}` returns all intersecting triangle index pairs `(triA, triB)` where `bvhB` is transformed by `bToA`. *)
  val intersectBvh : {bvhA : t, bvhB : t, bToA : Geom3d.mat4} -> (int * int) list

  (* `selfIntersections bvh` finds all non-adjacent intersecting triangle pairs `(i, j)` (`i < j`) within `bvh`. *)
  val selfIntersections : t -> (int * int) list
end
