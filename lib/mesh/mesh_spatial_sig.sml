(* 3D balanced KD-tree for point-cloud k-NN/radius search and adaptive 3D
   octree for hierarchical spatial partitioning of points and triangles.

   Area: Graphics *)
signature MESH_SPATIAL =
sig
  (* ---- Types ---- *)

  (* An immutable balanced 3D KD-tree indexing `(id, point3)` records. *)
  type kdtree

  (* An immutable adaptive 3D octree indexing `(id, box3)` or point entries. *)
  type octree

  (* Octree build parameters. *)
  type octree_config = {
    maxDepth : int,
    leafCapacity : int,
    padEps : real
  }

  (* Summary statistics of a built octree. *)
  type octree_stats = {
    itemCount : int,
    nodeCount : int,
    leafCount : int,
    maxDepthReached : int
  }

  (* ---- 3D KD-Tree ---- *)

  (* `buildKdTree pts` builds a balanced median-split 3D KD-tree over `(id, point3)` pairs. *)
  val buildKdTree : (int * Geom3d.point3) vector -> kdtree

  (* `kdSize tree` returns the number of indexed points in `tree`. *)
  val kdSize : kdtree -> int

  (* `kdBounds tree` returns the tight `Geom3d.bbox3` of all points in `tree`. *)
  val kdBounds : kdtree -> Geom3d.bbox3

  (* `kdNearest (tree, p)` returns `SOME (id, dist)` for the closest point to `p`, or `NONE` if empty. *)
  val kdNearest : kdtree * Geom3d.point3 -> (int * real) option

  (* `kdNearestK (tree, p, k)` returns up to `k` nearest `(id, dist)` pairs sorted by ascending distance. *)
  val kdNearestK : kdtree * Geom3d.point3 * int -> (int * real) list

  (* `kdQueryRadius (tree, center, radius)` returns all `(id, dist)` pairs with `dist <= radius`, sorted by ascending distance. *)
  val kdQueryRadius : kdtree * Geom3d.point3 * real -> (int * real) list

  (* `kdQueryBox (tree, box)` returns the caller IDs of all points inside or on `box`. *)
  val kdQueryBox : kdtree * Geom3d.box3 -> int list

  (* ---- Adaptive 3D Octree ---- *)

  (* Default octree configuration (`maxDepth = 10`, `leafCapacity = 16`, `padEps = 1.0e~6`). *)
  val defaultOctreeConfig : octree_config

  (* `buildPointOctree cfg pts` builds an adaptive octree over `(id, point3)` entries. *)
  val buildPointOctree : octree_config -> (int * Geom3d.point3) vector -> octree

  (* `buildBoxOctree cfg items` builds an adaptive octree over `(id, box3)` entries. *)
  val buildBoxOctree : octree_config -> (int * Geom3d.box3) vector -> octree

  (* `buildMeshOctree cfg m` builds an adaptive octree indexing all triangles of `m`. *)
  val buildMeshOctree : octree_config -> Mesh.t -> octree

  (* `octreeBounds oct` returns the root `Geom3d.bbox3` of `oct`. *)
  val octreeBounds : octree -> Geom3d.bbox3

  (* `octreeStats oct` returns node, leaf, and depth statistics of `oct`. *)
  val octreeStats : octree -> octree_stats

  (* `octreeLeafBoxes oct` returns `(depth, box3)` for every non-empty octree leaf cell. *)
  val octreeLeafBoxes : octree -> (int * Geom3d.box3) list

  (* `octreeQueryBox (oct, box)` returns deduplicated sorted item IDs overlapping `box`. *)
  val octreeQueryBox : octree * Geom3d.box3 -> int list

  (* `octreeQuerySphere (oct, center, radius)` returns deduplicated sorted item IDs whose cells/bounds overlap the sphere. *)
  val octreeQuerySphere : octree * Geom3d.point3 * real -> int list

  (* `octreeQueryRay (oct, ray, (tMin, tMax))` returns candidate item IDs in leaf cells intersected by `ray`. *)
  val octreeQueryRay : octree * Geom3d.ray3 * (real * real) -> int list
end
