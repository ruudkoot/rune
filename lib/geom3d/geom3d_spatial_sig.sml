(* 3D uniform spatial hash grid and periodic triclinic neighbor indexing.

   All spatial hash keys use `Word32` / bounded 31-bit-safe integers so
   `lib/geom3d` remains portable across 31-bit and 64-bit Standard ML hosts.

   Area: Graphics *)
signature GEOM3D_SPATIAL =
sig
  (* ---- Types ---- *)

  (* A 3D spatial index over `(id, point3)` pairs supporting radius, box, pair, and k-NN queries. *)
  type cell_grid

  (* A 3D periodic spatial index over `(id, point3)` pairs in a triclinic unit cell. *)
  type periodic_grid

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

     Raises: `Domain` if `cutoff < 0.0` or is non-finite.

     Example: `let val box : cell_box = {a = Geom3d.vec3 (3.0, 0.0, 0.0), b = Geom3d.vec3 (0.0, 10.0, 0.0), c = Geom3d.vec3 (0.0, 0.0, 10.0), periodic = (true, false, false)} val g = buildPeriodicGrid (box, 1.5) (Vector.fromList [(1, Geom3d.origin3)]) in case queryPeriodicPairs (g, 3.2) of [{i = 1, j = 1, shift = (1, 0, 0), dist}] => Real.abs (dist - 3.0) < 1.0e~12 | _ => false end` *)
  val queryPeriodicPairs : periodic_grid * real -> {
    i : int, j : int, shift : int * int * int, dist : real
  } list
end
