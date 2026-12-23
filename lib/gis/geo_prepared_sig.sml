(* Indexed prepared geometry for fast O(log n) 1-to-many topological predicates
   and distance queries over `GeoGeom.t`, matching `GeoTopo` on all inputs.

   Uses `Geom2dSpatial` R-trees over monotone segment chains and a fast
   per-ring point-location index.

   Area: Geospatial and GIS

   See also: `GEO_TOPO`, `GEO_GEOM`, `GEOM2D_SPATIAL` *)
signature GEO_PREPARED =
sig
  (* Opaque pre-indexed spatial representation of a `GeoGeom.t`. *)
  type t

  (* `prepare g` builds a spatial index over `g` for repeated predicate and distance queries.

     Example: `let val poly = Wkt.fromString "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0))" val p = prepare poly in intersects (p, GeoGeom.point (GeoGeom.xy (5.0, 5.0))) end` *)
  val prepare : GeoGeom.t -> t

  (* `geometry p` returns the underlying `GeoGeom.t` stored in `p`.

     Example: `GeoGeom.geomTypeName (geometry (prepare (GeoGeom.point (GeoGeom.xy (1.0, 2.0))))) = "Point"` *)
  val geometry : t -> GeoGeom.t

  (* `intersects (p, b)` returns `true` iff prepared geometry `p` intersects `b`.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `let val p = prepare (Wkt.fromString "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))") in intersects (p, GeoGeom.point (GeoGeom.xy (2.0, 2.0))) andalso not (intersects (p, GeoGeom.point (GeoGeom.xy (5.0, 5.0)))) end` *)
  val intersects : t * GeoGeom.t -> bool

  (* `contains (p, b)` returns `true` iff prepared geometry `p` topologically contains `b`.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `let val p = prepare (Wkt.fromString "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))") in contains (p, GeoGeom.point (GeoGeom.xy (2.0, 2.0))) andalso not (contains (p, GeoGeom.point (GeoGeom.xy (0.0, 2.0)))) end` *)
  val contains : t * GeoGeom.t -> bool

  (* `covers (p, b)` returns `true` iff every point of `b` lies in the interior or boundary of `p`.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `let val p = prepare (Wkt.fromString "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))") in covers (p, GeoGeom.point (GeoGeom.xy (0.0, 2.0))) end` *)
  val covers : t * GeoGeom.t -> bool

  (* `within (p, b)` returns `true` iff prepared geometry `p` lies topologically within `b`.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `let val p = prepare (GeoGeom.point (GeoGeom.xy (2.0, 2.0))) in within (p, Wkt.fromString "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))") end` *)
  val within : t * GeoGeom.t -> bool

  (* `disjoint (p, b)` returns `true` iff prepared geometry `p` and `b` have no points in common.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `let val p = prepare (Wkt.fromString "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))") in disjoint (p, GeoGeom.point (GeoGeom.xy (6.0, 6.0))) end` *)
  val disjoint : t * GeoGeom.t -> bool

  (* `distance (p, b)` computes the minimum planar Euclidean distance between `p` and `b`.

     Returns `Real.posInf` when either geometry is empty.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `let val p = prepare (Wkt.fromString "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))") in Real.abs (distance (p, GeoGeom.point (GeoGeom.xy (7.0, 2.0))) - 3.0) < 1.0e~12 end` *)
  val distance : t * GeoGeom.t -> real

  (* `nearestPoints (p, b)` returns closest points `(pa, pb)` between `p` and `b`, or `NONE` if empty.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `let val p = prepare (Wkt.fromString "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))") in case nearestPoints (p, GeoGeom.point (GeoGeom.xy (7.0, 2.0))) of SOME (pa, _) => Real.abs (#x pa - 4.0) < 1.0e~12 | NONE => false end` *)
  val nearestPoints : t * GeoGeom.t -> (GeoGeom.coord * GeoGeom.coord) option
end
