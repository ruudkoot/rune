(* Snap-rounded planar boolean overlays, noding, polygonization, line merging,
   splitting, snapping, and RFC 7946 antimeridian operations for `lib/gis`.

   Area: Geospatial and GIS

   See also: `GEO_GEOM`, `GEO_TOPO`, `GIS_LIMITS` *)
signature GEO_OVERLAY =
sig
  (* ---- Binary and n-ary boolean operations ---- *)

  (* `union (a, b)` computes the planar boolean union of `a` and `b`.

     Raises: `GisError.GisError` with `InvalidCrs` on SRID mismatch or `LimitExceeded`.

     Example: `Real.abs (GeoTopo.area (union (Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))", Wkt.fromString "POLYGON ((1 0, 3 0, 3 2, 1 2, 1 0))")) - 6.0) < 1.0e~9` *)
  val union : GeoGeom.t * GeoGeom.t -> GeoGeom.t

  (* `unionWith lim (a, b)` computes the planar union enforcing explicit resource limits `lim`.

     Raises: `GisError.GisError` with `InvalidCrs` or `LimitExceeded`. *)
  val unionWith : GisLimits.limits -> GeoGeom.t * GeoGeom.t -> GeoGeom.t

  (* `unaryUnion geoms` computes the planar union of all geometries in `geoms`.

     Raises: `GisError.GisError` with `InvalidCrs` or `LimitExceeded`.

     Example: `Real.abs (GeoTopo.area (unaryUnion (Vector.fromList [Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))", Wkt.fromString "POLYGON ((1 0, 3 0, 3 2, 1 2, 1 0))"])) - 6.0) < 1.0e~9` *)
  val unaryUnion : GeoGeom.t vector -> GeoGeom.t

  (* `unaryUnionWith lim geoms` computes `unaryUnion geoms` under explicit limits `lim`.

     Raises: `GisError.GisError` with `InvalidCrs` or `LimitExceeded`. *)
  val unaryUnionWith : GisLimits.limits -> GeoGeom.t vector -> GeoGeom.t

  (* `cascadedUnion geoms` computes the union via spatial sorting and balanced binary merging.

     Raises: `GisError.GisError` with `InvalidCrs` or `LimitExceeded`.

     Example: `Real.abs (GeoTopo.area (cascadedUnion (Vector.fromList [Wkt.fromString "POLYGON ((0 0, 1 0, 1 1, 0 1, 0 0))", Wkt.fromString "POLYGON ((1 0, 2 0, 2 1, 1 1, 1 0))", Wkt.fromString "POLYGON ((2 0, 3 0, 3 1, 2 1, 2 0))"])) - 3.0) < 1.0e~9` *)
  val cascadedUnion : GeoGeom.t vector -> GeoGeom.t

  (* `cascadedUnionWith lim geoms` computes `cascadedUnion geoms` under explicit limits `lim`.

     Raises: `GisError.GisError` with `InvalidCrs` or `LimitExceeded`. *)
  val cascadedUnionWith : GisLimits.limits -> GeoGeom.t vector -> GeoGeom.t

  (* `intersection (a, b)` computes the planar boolean intersection of `a` and `b`.

     Raises: `GisError.GisError` with `InvalidCrs` on SRID mismatch or `LimitExceeded`.

     Example: `Real.abs (GeoTopo.area (intersection (Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))", Wkt.fromString "POLYGON ((1 0, 3 0, 3 2, 1 2, 1 0))")) - 2.0) < 1.0e~9` *)
  val intersection : GeoGeom.t * GeoGeom.t -> GeoGeom.t

  (* `intersectionWith lim (a, b)` computes `intersection (a, b)` under explicit limits `lim`.

     Raises: `GisError.GisError` with `InvalidCrs` or `LimitExceeded`. *)
  val intersectionWith : GisLimits.limits -> GeoGeom.t * GeoGeom.t -> GeoGeom.t

  (* `difference (a, b)` computes the planar boolean difference `a \ b`.

     Raises: `GisError.GisError` with `InvalidCrs` on SRID mismatch or `LimitExceeded`.

     Example: `Real.abs (GeoTopo.area (difference (Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))", Wkt.fromString "POLYGON ((1 0, 3 0, 3 2, 1 2, 1 0))")) - 2.0) < 1.0e~9` *)
  val difference : GeoGeom.t * GeoGeom.t -> GeoGeom.t

  (* `differenceWith lim (a, b)` computes `difference (a, b)` under explicit limits `lim`.

     Raises: `GisError.GisError` with `InvalidCrs` or `LimitExceeded`. *)
  val differenceWith : GisLimits.limits -> GeoGeom.t * GeoGeom.t -> GeoGeom.t

  (* `symDifference (a, b)` computes the planar symmetric difference `(a \ b) U (b \ a)`.

     Raises: `GisError.GisError` with `InvalidCrs` on SRID mismatch or `LimitExceeded`.

     Example: `Real.abs (GeoTopo.area (symDifference (Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))", Wkt.fromString "POLYGON ((1 0, 3 0, 3 2, 1 2, 1 0))")) - 4.0) < 1.0e~9` *)
  val symDifference : GeoGeom.t * GeoGeom.t -> GeoGeom.t

  (* `symDifferenceWith lim (a, b)` computes `symDifference (a, b)` under explicit limits `lim`.

     Raises: `GisError.GisError` with `InvalidCrs` or `LimitExceeded`. *)
  val symDifferenceWith : GisLimits.limits -> GeoGeom.t * GeoGeom.t -> GeoGeom.t

  (* ---- Clipping, noding, polygonization, and snapping ---- *)

  (* `clipByRect (rect, g)` clips geometry `g` against axis-aligned bounding box `rect`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `rect` is inverted or non-finite.

     Example: `Real.abs (GeoTopo.area (clipByRect ({minX = 0.0, minY = 0.0, maxX = 1.5, maxY = 2.0}, Wkt.fromString "POLYGON ((0 0, 3 0, 3 2, 0 2, 0 0))")) - 3.0) < 1.0e~9` *)
  val clipByRect : GeoGeom.bbox * GeoGeom.t -> GeoGeom.t

  (* `polygonize geoms` builds closed valid polygons from noded linework in `geoms`.

     Raises: `GisError.GisError` with `InvalidCrs` or `LimitExceeded`.

     Example: `Real.abs (GeoTopo.area (polygonize (Vector.fromList [Wkt.fromString "LINESTRING (0 0, 2 0)", Wkt.fromString "LINESTRING (2 0, 2 2, 0 2, 0 0)"])) - 4.0) < 1.0e~9` *)
  val polygonize : GeoGeom.t vector -> GeoGeom.t

  (* `polygonizeWith lim geoms` polygonizes `geoms` under explicit limits `lim`.

     Raises: `GisError.GisError` with `InvalidCrs` or `LimitExceeded`. *)
  val polygonizeWith : GisLimits.limits -> GeoGeom.t vector -> GeoGeom.t

  (* `lineMerge g` merges connected degree-2 line segments in `g` into maximal LineStrings.

     Example: `GeoGeom.partCount (lineMerge (Wkt.fromString "MULTILINESTRING ((0 0, 1 0), (1 0, 2 0))")) = 1` *)
  val lineMerge : GeoGeom.t -> GeoGeom.t

  (* `node g` splits all segments in `g` at intersections and deduplicates coincident sub-segments.

     Raises: `GisError.GisError` with `LimitExceeded` if limits are exceeded.

     Example: `GeoGeom.partCount (node (Wkt.fromString "MULTILINESTRING ((0 0, 2 2), (0 2, 2 0))")) = 4` *)
  val node : GeoGeom.t -> GeoGeom.t

  (* `nodeWith lim g` nodes segments in `g` under explicit limits `lim`.

     Raises: `GisError.GisError` with `LimitExceeded` if limits are exceeded. *)
  val nodeWith : GisLimits.limits -> GeoGeom.t -> GeoGeom.t

  (* `snap (tol, g, target)` snaps vertices and segments of `g` to vertices of `target` within `tol`.

     Raises: `GisError.GisError` with `InvalidCrs` on SRID mismatch or `InvalidGeometry` on negative `tol`.

     Example: `GeoTopo.intersects (snap (0.2, GeoGeom.point (GeoGeom.xy (0.05, 0.0)), GeoGeom.point (GeoGeom.xy (0.0, 0.0))), GeoGeom.point (GeoGeom.xy (0.0, 0.0)))` *)
  val snap : real * GeoGeom.t * GeoGeom.t -> GeoGeom.t

  (* `splitByLine (g, blade)` splits polygons or lines in `g` along cutting lines `blade`.

     Raises: `GisError.GisError` with `InvalidCrs` on SRID mismatch.

     Example: `GeoGeom.partCount (splitByLine (Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))", Wkt.fromString "LINESTRING (1 -1, 1 3)")) = 2` *)
  val splitByLine : GeoGeom.t * GeoGeom.t -> GeoGeom.t

  (* ---- Antimeridian normalization ---- *)

  (* `cutAntimeridian g` splits lines and polygons crossing `lon = +/-180` per RFC 7946.

     Example: `GeoGeom.partCount (cutAntimeridian (Wkt.fromString "LINESTRING (170 0, -170 0)")) = 2` *)
  val cutAntimeridian : GeoGeom.t -> GeoGeom.t

  (* `wrapAntimeridian g` wraps longitudes into `[-180, 180]` and cuts crossing geometries cleanly.

     Example: `case GeoGeom.envelope (wrapAntimeridian (GeoGeom.point (GeoGeom.xy (190.0, 10.0)))) of SOME b => Real.abs (#minX b + 170.0) < 1.0e~9 | NONE => false` *)
  val wrapAntimeridian : GeoGeom.t -> GeoGeom.t
end
