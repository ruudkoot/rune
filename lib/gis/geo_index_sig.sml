(* Polymorphic planar R-tree spatial index, 2D Hilbert and Morton Z-order
   encoders, and S2-cell spherical spatial index for `lib/gis`.

   Supports exact filter-and-refine queries, kNN, within-distance searches,
   and dual-tree spatial joins.

   Area: Geospatial and GIS

   See also: `GEOM2D_SPATIAL`, `GEO_TOPO`, `GEO_PREPARED`, `GEO_SPHERE`, `S2_CELL` *)
signature GEO_INDEX =
sig
  (* ---- Planar polymorphic R-tree spatial index ---- *)

  (* Immutable planar spatial index storing `'a` values paired with `GeoGeom.t` geometries. *)
  type 'a t

  (* The empty planar spatial index.

     Example: `GeoIndex.size GeoIndex.empty = 0` *)
  val empty : 'a t

  (* `bulkLoad entries` constructs a balanced STR-packed R-tree from `(value, geom)` pairs.

     Example: `GeoIndex.size (GeoIndex.bulkLoad (Vector.fromList [("p", GeoGeom.point (GeoGeom.xy (1.0, 2.0)))])) = 1` *)
  val bulkLoad : ('a * GeoGeom.t) vector -> 'a t

  (* `insert (idx, value, geom)` returns a new index containing `(value, geom)`.

     Example: `GeoIndex.size (GeoIndex.insert (GeoIndex.empty, 1, GeoGeom.point (GeoGeom.xy (0.0, 0.0)))) = 1` *)
  val insert : 'a t * 'a * GeoGeom.t -> 'a t

  (* `delete (idx, geom, pred)` removes the first entry intersecting `geom`'s bounds matching `pred`.

     Example: `let val g = GeoGeom.point (GeoGeom.xy (1.0, 1.0)) val idx = GeoIndex.insert (GeoIndex.empty, "a", g) in GeoIndex.size (GeoIndex.delete (idx, g, fn x => x = "a")) = 0 end` *)
  val delete : 'a t * GeoGeom.t * ('a -> bool) -> 'a t

  (* `deleteInBox (idx, bbox, pred)` removes the first entry overlapping `bbox` whose value satisfies `pred`. *)
  val deleteInBox : 'a t * GeoGeom.bbox * ('a -> bool) -> 'a t

  (* `size idx` returns the total number of entries stored in `idx`. *)
  val size : 'a t -> int

  (* `bounds idx` returns the enclosing 2D bounding box of all finite entries in `idx`, or `NONE` if empty. *)
  val bounds : 'a t -> GeoGeom.bbox option

  (* `queryBox (idx, bbox)` returns all entries whose geometries intersect `bbox` (filter-and-refine).

     Example: `List.length (GeoIndex.queryBox (GeoIndex.bulkLoad (Vector.fromList [(1, GeoGeom.point (GeoGeom.xy (1.0, 1.0))), (2, GeoGeom.point (GeoGeom.xy (5.0, 5.0)))]), {minX = 0.0, minY = 0.0, maxX = 2.0, maxY = 2.0})) = 1` *)
  val queryBox : 'a t * GeoGeom.bbox -> ('a * GeoGeom.t) list

  (* `queryGeom (idx, query)` returns all entries whose geometries topologically intersect `query`.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `List.length (GeoIndex.queryGeom (GeoIndex.bulkLoad (Vector.fromList [(1, GeoGeom.point (GeoGeom.xy (1.0, 1.0)))]), Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))")) = 1` *)
  val queryGeom : 'a t * GeoGeom.t -> ('a * GeoGeom.t) list

  (* `nearestK (idx, query, k)` returns up to `k` `(value, geom, dist)` tuples nearest to `query`, sorted ascending.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `case GeoIndex.nearestK (GeoIndex.bulkLoad (Vector.fromList [("a", GeoGeom.point (GeoGeom.xy (3.0, 4.0))), ("b", GeoGeom.point (GeoGeom.xy (10.0, 0.0)))]), GeoGeom.point (GeoGeom.xy (0.0, 0.0)), 1) of [("a", _, d)] => Real.abs (d - 5.0) < 1.0e~12 | _ => false` *)
  val nearestK : 'a t * GeoGeom.t * int -> ('a * GeoGeom.t * real) list

  (* `withinDistance (idx, query, maxDist)` returns all entries with `GeoTopo.distance (query, g) <= maxDist`.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `List.length (GeoIndex.withinDistance (GeoIndex.bulkLoad (Vector.fromList [("a", GeoGeom.point (GeoGeom.xy (3.0, 4.0)))]), GeoGeom.point (GeoGeom.xy (0.0, 0.0)), 5.0)) = 1` *)
  val withinDistance : 'a t * GeoGeom.t * real -> ('a * GeoGeom.t * real) list

  (* `spatialJoin (a, b)` returns all intersecting `(entryA, entryB)` pairs between indexes `a` and `b`.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `List.length (GeoIndex.spatialJoin (GeoIndex.bulkLoad (Vector.fromList [(1, GeoGeom.point (GeoGeom.xy (1.0, 1.0)))]), GeoIndex.bulkLoad (Vector.fromList [("box", Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))")]))) = 1` *)
  val spatialJoin : 'a t * 'b t -> (('a * GeoGeom.t) * ('b * GeoGeom.t)) list

  (* ---- 2D Hilbert and Morton Z-order space-filling curves ---- *)

  (* `hilbertEncode bits (x, y)` encodes integer `(x, y)` in `[0, 2^bits - 1]` to a 64-bit Hilbert index.

     `bits` must be in `1..30`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `bits`, `x`, or `y` is out of range.

     Example: `GeoIndex.hilbertDecode 8 (GeoIndex.hilbertEncode 8 (13, 27)) = (13, 27)` *)
  val hilbertEncode : int -> int * int -> Word64.word

  (* `hilbertDecode bits d` decodes a 64-bit Hilbert curve index `d` of order `bits` (`1..30`) back to `(x, y)`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `bits` is outside `1..30`. *)
  val hilbertDecode : int -> Word64.word -> int * int

  (* `hilbertEncodePoint bbox (x, y)` quantizes `(x, y)` inside `bbox` to a 60-bit (`bits = 30`) Hilbert key.

     Raises: `GisError.GisError` with `InvalidGeometry` if `bbox` is invalid or coordinates are non-finite. *)
  val hilbertEncodePoint : GeoGeom.bbox -> real * real -> Word64.word

  (* `mortonEncode bits (x, y)` interleaves `bits` (`1..30`) of `(x, y)` into a 64-bit Z-order Morton key.

     Raises: `GisError.GisError` with `InvalidGridCell` if `bits`, `x`, or `y` is out of range.

     Example: `GeoIndex.mortonDecode 8 (GeoIndex.mortonEncode 8 (13, 27)) = (13, 27)` *)
  val mortonEncode : int -> int * int -> Word64.word

  (* `mortonDecode bits code` de-interleaves a 64-bit Z-order Morton key of order `bits` (`1..30`) to `(x, y)`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `bits` is outside `1..30`. *)
  val mortonDecode : int -> Word64.word -> int * int

  (* ---- S2-cell-backed spherical spatial index ---- *)

  (* Immutable spherical spatial index over `S2Cell` coverings and `GeoSphere` polygons. *)
  type 'a sphere_index

  (* The empty spherical spatial index.

     Example: `GeoIndex.sphereSize GeoIndex.emptySphere = 0` *)
  val emptySphere : 'a sphere_index

  (* `bulkLoadSphere entries` builds a spherical spatial index from `(value, s2_polygon)` pairs.

     Example: `GeoIndex.sphereSize (GeoIndex.bulkLoadSphere (Vector.fromList [("cell", S2Cell.cellPolygon (S2Cell.fromToken "14"))])) = 1` *)
  val bulkLoadSphere : ('a * GeoSphere.s2_polygon) vector -> 'a sphere_index

  (* `insertSphere (idx, value, poly)` adds `(value, poly)` to spherical index `idx`. *)
  val insertSphere : 'a sphere_index * 'a * GeoSphere.s2_polygon -> 'a sphere_index

  (* `sphereSize idx` returns the number of polygons indexed in `idx`. *)
  val sphereSize : 'a sphere_index -> int

  (* `querySphereCap (idx, cap)` returns all entries intersecting spherical cap `cap`.

     Example: `List.length (GeoIndex.querySphereCap (GeoIndex.bulkLoadSphere (Vector.fromList [("c", S2Cell.cellPolygon (S2Cell.fromToken "14"))]), GeoSphere.capFromAxisAngle (S2Cell.toPoint (S2Cell.fromToken "14"), 0.05))) = 1` *)
  val querySphereCap : 'a sphere_index * GeoSphere.s2_cap -> ('a * GeoSphere.s2_polygon) list

  (* `querySphereRect (idx, rect)` returns all entries intersecting lat-lng rectangle `rect`. *)
  val querySphereRect : 'a sphere_index * GeoSphere.s2_lat_lng_rect -> ('a * GeoSphere.s2_polygon) list

  (* `querySpherePolygon (idx, poly)` returns all entries intersecting spherical polygon `poly`. *)
  val querySpherePolygon : 'a sphere_index * GeoSphere.s2_polygon -> ('a * GeoSphere.s2_polygon) list

  (* `nearestKSphere (idx, pt, k)` returns up to `k` `(value, poly, angleRad)` entries nearest to `pt`. *)
  val nearestKSphere : 'a sphere_index * GeoSphere.s2_point * int -> ('a * GeoSphere.s2_polygon * real) list
end
