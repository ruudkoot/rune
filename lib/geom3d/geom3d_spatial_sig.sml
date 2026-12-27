(* 3D spatial acceleration structures: uniform spatial hash grid, periodic
   triclinic neighbor grid, exact median-split 3D KD-tree, and adaptive 3D
   point/bounding-box Octree shared by `lib/geom3d`, `lib/mesh`, `lib/astro`,
   and `lib/chem`.

   All spatial hash keys use `Word32` / bounded 31-bit-safe integers so
   `lib/geom3d` remains portable across 31-bit and 64-bit Standard ML hosts.

   Area: Graphics

   Equivalents: SciPy `scipy.spatial.cKDTree`; CGAL `Kd_tree` / `Octree`;
   nanoflann; `lib/geom2d` `Geom2dSpatial`. *)
signature GEOM3D_SPATIAL =
sig
  (* ---- Types ---- *)

  (* Uniform voxel hash grid over 3D `(id, point3)` items. *)
  type cell_grid

  (* Periodic triclinic neighbor grid over 3D `(id, point3)` items. *)
  type periodic_grid

  (* Balanced 3D KD-tree over `(id, point3)` items supporting exact k-NN and radius queries. *)
  type kdtree

  (* Adaptive 3D Octree over `(id, box3)` items supporting ray, box, and sphere queries. *)
  type octree

  (* A possibly triclinic unit cell spanned by basis vectors `a`, `b`, `c` with per-axis periodicity flags. *)
  type cell_box = {
    a : Geom3d.vec3,
    b : Geom3d.vec3,
    c : Geom3d.vec3,
    periodic : bool * bool * bool
  }

  (* ---- Non-periodic spatial queries ---- *)

  (* `buildCellGrid cellSize pts` constructs a 3D spatial index with uniform voxel size `cellSize`.

     Raises: `Domain` if `cellSize <= 0.0`, `cellSize` is non-finite, or any point has a non-finite coordinate.

     Example: `List.length (queryBox (buildCellGrid 2.0 (Vector.fromList [(1, Geom3d.pt3 (1.0, 1.0, 1.0))]), {minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 2.0, maxY = 2.0, maxZ = 2.0})) = 1` *)
  val buildCellGrid : real -> (int * Geom3d.point3) vector -> cell_grid

  (* `queryRadius (grid, center, radius)` returns `(id, dist)` for all points within Euclidean distance `radius` of `center`.

     Raises: `Domain` if `radius < 0.0`, `radius` is non-finite, or `center` has a non-finite coordinate.

     Example: `case queryRadius (buildCellGrid 2.0 (Vector.fromList [(7, Geom3d.pt3 (3.0, 4.0, 0.0))]), Geom3d.origin3, 5.0) of [(id, d)] => id = 7 andalso Real.abs (d - 5.0) < 1.0e~12 | _ => false` *)
  val queryRadius : cell_grid * Geom3d.point3 * real -> (int * real) list

  (* `queryBox (grid, box)` returns the caller IDs of all points inside or on the boundary of `box`.

     Raises: `Domain` if any coordinate of `box` is NaN.

     Example: `queryBox (buildCellGrid 1.0 (Vector.fromList [(3, Geom3d.pt3 (1.0, 2.0, 3.0)), (4, Geom3d.pt3 (5.0, 5.0, 5.0))]), {minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 3.0, maxY = 3.0, maxZ = 3.0}) = [3]` *)
  val queryBox : cell_grid * Geom3d.box3 -> int list

  (* `queryPairsWithin (grid, cutoff)` returns `(idA, idB, dist)` for all distinct point pairs with `dist <= cutoff`.

     Raises: `Domain` if `cutoff < 0.0` or is non-finite.

     Example: `case queryPairsWithin (buildCellGrid 2.0 (Vector.fromList [(10, Geom3d.origin3), (20, Geom3d.pt3 (0.0, 0.0, 1.5))]), 2.0) of [(10, 20, d)] => Real.abs (d - 1.5) < 1.0e~12 | _ => false` *)
  val queryPairsWithin : cell_grid * real -> (int * int * real) list

  (* `nearestK (grid, center, k)` returns up to `k` `(id, dist)` pairs nearest to `center`, sorted by ascending distance.

     Raises: `Domain` if `k < 0` or `center` has a non-finite coordinate.

     Example: `case nearestK (buildCellGrid 2.0 (Vector.fromList [(1, Geom3d.pt3 (5.0, 0.0, 0.0)), (2, Geom3d.pt3 (1.0, 0.0, 0.0))]), Geom3d.origin3, 1) of [(2, d)] => Real.abs (d - 1.0) < 1.0e~12 | _ => false` *)
  val nearestK : cell_grid * Geom3d.point3 * int -> (int * real) list

  (* ---- Periodic triclinic spatial queries ---- *)

  (* `buildPeriodicGrid (box, cellSize) pts` builds a periodic neighbor index over `pts` in cell `box`.

     Raises: `Domain` if `cellSize <= 0.0`, `cellSize` is non-finite, `box` has non-finite vectors or `|a . (b x c)| <= 1e~12`, or any point has a non-finite coordinate.

     Example: `let val box : cell_box = {a = Geom3d.vec3 (4.0, 0.0, 0.0), b = Geom3d.vec3 (0.0, 4.0, 0.0), c = Geom3d.vec3 (0.0, 0.0, 4.0), periodic = (true, true, true)} val g = buildPeriodicGrid (box, 2.0) (Vector.fromList [(1, Geom3d.pt3 (0.5, 0.0, 0.0)), (2, Geom3d.pt3 (3.5, 0.0, 0.0))]) in List.length (queryPeriodicPairs (g, 1.5)) = 1 end` *)
  val buildPeriodicGrid : cell_box * real -> (int * Geom3d.point3) vector -> periodic_grid

  (* `queryPeriodicPairs (grid, cutoff)` returns canonical periodic half-pairs `{i, j, shift, dist}` within `cutoff`.

     Each pair satisfies `dist = ||(pos[j] + sx*a + sy*b + sz*c) - pos[i]|| <= cutoff` and preserves self-images
     when `cutoff` reaches across a periodic cell boundary without double-counting.

     Raises: `Domain` if `cutoff < 0.0`, `cutoff` is non-finite, or the required periodic cell shift exceeds integer bounds.

     Example: `let val box : cell_box = {a = Geom3d.vec3 (3.0, 0.0, 0.0), b = Geom3d.vec3 (0.0, 10.0, 0.0), c = Geom3d.vec3 (0.0, 0.0, 10.0), periodic = (true, false, false)} val g = buildPeriodicGrid (box, 1.5) (Vector.fromList [(1, Geom3d.origin3)]) in case queryPeriodicPairs (g, 3.2) of [{i = 1, j = 1, shift = (1, 0, 0), dist}] => Real.abs (dist - 3.0) < 1.0e~12 | _ => false end` *)
  val queryPeriodicPairs : periodic_grid * real -> {
    i : int, j : int, shift : int * int * int, dist : real
  } list

  (* ---- Balanced 3D KD-tree ---- *)

  (* `buildKdTree pts` builds a balanced median-split 3D KD-tree over `(id, point3)` items.

     Raises: `Domain` if any point contains non-finite coordinates.

     Equivalents: SciPy `scipy.spatial.cKDTree`; nanoflann `KDTreeSingleIndexAdaptor`. *)
  val buildKdTree : (int * Geom3d.point3) vector -> kdtree

  (* `kdSize tree` returns the number of indexed points in `tree`. *)
  val kdSize : kdtree -> int

  (* `kdNearest (tree, query)` returns `SOME (id, dist)` for the closest point to `query`, or `NONE` if `tree` is empty.

     Raises: `Domain` if `query` has non-finite coordinates. *)
  val kdNearest : kdtree * Geom3d.point3 -> (int * real) option

  (* `kdNearestK (tree, query, k)` returns up to `k` nearest `(id, dist)` pairs sorted ascending by distance.

     Raises: `Domain` if `k < 0` or `query` is non-finite. *)
  val kdNearestK : kdtree * Geom3d.point3 * int -> (int * real) list

  (* `kdQueryRadius (tree, center, radius)` returns all `(id, dist)` pairs with Euclidean distance `<= radius` sorted ascending.

     Raises: `Domain` if `radius < 0.0`, `radius` is non-finite, or `center` is non-finite. *)
  val kdQueryRadius : kdtree * Geom3d.point3 * real -> (int * real) list

  (* `kdQueryBox (tree, box)` returns sorted caller IDs of all points contained in `box`.

     Raises: `Domain` if any coordinate of `box` is NaN. *)
  val kdQueryBox : kdtree * Geom3d.box3 -> int list

  (* ---- Adaptive 3D Octree ---- *)

  (* `buildOctree {maxDepth, maxLeafItems} items` builds an adaptive 3D Octree over `(id, box3)` items.

     Raises: `Domain` if `maxDepth <= 0`, `maxLeafItems <= 0`, or any box contains non-finite or inverted coordinates.

     Equivalents: CGAL `Octree`; PCL `OctreePointCloud`. *)
  val buildOctree : {maxDepth : int, maxLeafItems : int} -> (int * Geom3d.box3) vector -> octree

  (* `octreeBounds tree` returns the root bounding box of `tree`, or `NONE` if empty. *)
  val octreeBounds : octree -> Geom3d.box3 option

  (* `octreeQueryBox (tree, box)` returns sorted deduplicated caller IDs whose bounds intersect `box`.

     Raises: `Domain` if any coordinate of `box` is NaN. *)
  val octreeQueryBox : octree * Geom3d.box3 -> int list

  (* `octreeQuerySphere (tree, center, radius)` returns sorted deduplicated caller IDs whose bounds intersect `(center, radius)`.

     Raises: `Domain` if `radius < 0.0`, `radius` is non-finite, or `center` is non-finite. *)
  val octreeQuerySphere : octree * Geom3d.point3 * real -> int list

  (* `octreeQueryRay (tree, origin, dir, tMax)` returns candidate caller IDs whose boxes are hit by ray `origin + t * dir` for `0 <= t <= tMax`. *)
  val octreeQueryRay : octree * Geom3d.point3 * Geom3d.vec3 * real -> int list
end
