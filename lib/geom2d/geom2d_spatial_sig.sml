(* 2D spatial indexing structures: Barnes-Hut quadtree, STR/dynamic 2D R-tree,
   and 31-bit-safe uniform spatial hash grid.

   All index keys and cell hashes use `Word32` / bounded 31-bit-safe integers
   so `lib/geom2d` remains portable across 31-bit and 64-bit Standard ML hosts.

   Area: Graphics *)
signature GEOM2D_SPATIAL =
sig
  (* ---- Types ---- *)

  (* A weighted 2D point body stored in a Barnes-Hut quadtree. *)
  type body = {id : int, pos : Geom2d.point, mass : real}

  (* Second-order central mass moments `(qxx, qxy, qyy)` around a cell's center of mass. *)
  type quad_moment = {qxx : real, qxy : real, qyy : real}

  (* A Barnes-Hut leaf or accepted multipole cell passed to `foldForces`. *)
  type force_node = {
    pos : Geom2d.point,
    mass : real,
    distSq : real,
    quadrupole : quad_moment option
  }

  (* A 2D Barnes-Hut quadtree supporting multipole force folding and spatial queries. *)
  type quadtree

  (* A 2D R-tree storing `(id, box)` entries with STR bulk-loading and dynamic updates. *)
  type rtree

  (* A 2D uniform grid spatial hash over `(id, box)` entries. *)
  type spatial_hash

  (* ---- Barnes-Hut quadtree ---- *)

  (* `buildQuadtree opts bodies` constructs a 2D Barnes-Hut quadtree from `bodies`.

     Depth is capped at 32 so coincident or sub-ULP points collect into one leaf.
     If `quadrupole` is `true`, each cell caches second-order central moments.

     Example: `quadSize (buildQuadtree {quadrupole = false} (Vector.fromList [{id = 0, pos = Geom2d.pt (1.0, 2.0), mass = 1.0}])) = 1` *)
  val buildQuadtree : {quadrupole : bool} -> body vector -> quadtree

  (* `foldForces opts qt target f init` folds Barnes-Hut cell approximations toward `target`.

     Cells satisfying `cellSize < theta * dist` are passed as one aggregate `force_node`
     with `distSq = dx * dx + dy * dy + softening * softening`.

     Example: `let val qt = buildQuadtree {quadrupole = false} (Vector.fromList [{id = 0, pos = Geom2d.pt (3.0, 4.0), mass = 2.0}]) in Real.== (foldForces {theta = 0.5, softening = 0.0} qt Geom2d.origin (fn (n, acc) => acc + #mass n) 0.0, 2.0) end` *)
  val foldForces : {theta : real, softening : real} -> quadtree -> Geom2d.point -> (force_node * 'a -> 'a) -> 'a -> 'a

  (* `queryQuadBox (qt, box)` returns all bodies whose positions lie inside `box`.

     Example: `List.length (queryQuadBox (buildQuadtree {quadrupole = false} (Vector.fromList [{id = 1, pos = Geom2d.pt (2.0, 2.0), mass = 1.0}]), Geom2d.boxFromRect {x = 0.0, y = 0.0, width = 5.0, height = 5.0})) = 1` *)
  val queryQuadBox : quadtree * Geom2d.box -> body list

  (* `nearestKQuad (qt, p, k)` returns the `k` bodies nearest to `p`, sorted by ascending distance.

     Example: `List.length (nearestKQuad (buildQuadtree {quadrupole = false} (Vector.fromList [{id = 1, pos = Geom2d.pt (1.0, 0.0), mass = 1.0}, {id = 2, pos = Geom2d.pt (5.0, 0.0), mass = 1.0}]), Geom2d.origin, 1)) = 1` *)
  val nearestKQuad : quadtree * Geom2d.point * int -> (body * real) list

  (* `quadBounds qt` returns the tight bounding box of all bodies in `qt`, or `EmptyBox`. *)
  val quadBounds : quadtree -> Geom2d.bbox

  (* `quadSize qt` returns the number of finite bodies stored in `qt`. *)
  val quadSize : quadtree -> int

  (* ---- 2D R-tree ---- *)

  (* The empty 2D R-tree.

     Example: `rtreeSize emptyRtree = 0` *)
  val emptyRtree : rtree

  (* `bulkLoadRtree entries` builds a 2D R-tree from `(id, box)` pairs using STR packing.

     Example: `rtreeSize (bulkLoadRtree (Vector.fromList [(1, Geom2d.boxFromRect {x = 0.0, y = 0.0, width = 2.0, height = 2.0})])) = 1` *)
  val bulkLoadRtree : (int * Geom2d.box) vector -> rtree

  (* `insertRtree (tree, id, box)` returns a new R-tree with `(id, box)` inserted.

     Example: `rtreeSize (insertRtree (emptyRtree, 7, Geom2d.boxFromRect {x = 1.0, y = 1.0, width = 2.0, height = 2.0})) = 1` *)
  val insertRtree : rtree * int * Geom2d.box -> rtree

  (* `deleteRtree (tree, id, box)` removes one entry matching `id` whose bounds overlap `box`.

     Example: `let val b = Geom2d.boxFromRect {x = 0.0, y = 0.0, width = 3.0, height = 3.0} in rtreeSize (deleteRtree (insertRtree (emptyRtree, 4, b), 4, b)) = 0 end` *)
  val deleteRtree : rtree * int * Geom2d.box -> rtree

  (* `queryRtreeBox (tree, box)` returns the ids of all entries whose boxes intersect `box`.

     Example: `queryRtreeBox (bulkLoadRtree (Vector.fromList [(3, Geom2d.boxFromRect {x = 1.0, y = 1.0, width = 2.0, height = 2.0})]), Geom2d.boxFromRect {x = 2.0, y = 2.0, width = 5.0, height = 5.0}) = [3]` *)
  val queryRtreeBox : rtree * Geom2d.box -> int list

  (* `queryRtreePoint (tree, p, radius)` returns ids of entries within Euclidean distance `radius` of `p`.

     Example: `queryRtreePoint (bulkLoadRtree (Vector.fromList [(5, Geom2d.boxFromRect {x = 3.0, y = 4.0, width = 1.0, height = 1.0})]), Geom2d.origin, 5.0) = [5]` *)
  val queryRtreePoint : rtree * Geom2d.point * real -> int list

  (* `nearestKRtree (tree, p, k)` returns up to `k` `(id, dist)` pairs nearest to `p`, sorted ascending.

     Example: `case nearestKRtree (bulkLoadRtree (Vector.fromList [(9, Geom2d.boxFromRect {x = 3.0, y = 4.0, width = 1.0, height = 1.0})]), Geom2d.origin, 1) of [(id, d)] => id = 9 andalso Real.abs (d - 5.0) < 1.0e~12 | _ => false` *)
  val nearestKRtree : rtree * Geom2d.point * int -> (int * real) list

  (* `rtreeSize tree` returns the number of entries in `tree`. *)
  val rtreeSize : rtree -> int

  (* `rtreeBounds tree` returns the bounding box enclosing all entries in `tree`, or `EmptyBox`. *)
  val rtreeBounds : rtree -> Geom2d.bbox

  (* ---- Uniform spatial hash ---- *)

  (* `buildHash cellSize entries` builds a uniform grid hash with cell width `cellSize`.

     Raises: `Domain` if `cellSize <= 0.0` or is non-finite.

     Example: `hashSize (buildHash 10.0 (Vector.fromList [(1, Geom2d.boxFromRect {x = 0.0, y = 0.0, width = 5.0, height = 5.0})])) = 1` *)
  val buildHash : real -> (int * Geom2d.box) vector -> spatial_hash

  (* `queryHashBox (hash, box)` returns the deduplicated ids of entries whose boxes intersect `box`.

     Example: `queryHashBox (buildHash 10.0 (Vector.fromList [(2, Geom2d.boxFromRect {x = 1.0, y = 1.0, width = 3.0, height = 3.0})]), Geom2d.boxFromRect {x = 2.0, y = 2.0, width = 2.0, height = 2.0}) = [2]` *)
  val queryHashBox : spatial_hash * Geom2d.box -> int list

  (* `hashSize hash` returns the number of finite entries indexed in `hash`. *)
  val hashSize : spatial_hash -> int
end
