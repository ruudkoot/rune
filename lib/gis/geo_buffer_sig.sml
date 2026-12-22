(* Planar offset-curve buffering and erosion engine supporting round, flat,
   and square end caps, round, mitre, and bevel joins, and single-sided buffers.

   Area: Geospatial and GIS

   See also: `GEO_GEOM`, `GEO_OVERLAY`, `GIS_LIMITS` *)
signature GEO_BUFFER =
sig
  (* End-cap geometry style applied to open line endpoints and points. *)
  datatype cap_style =
      CapRound   (* Semicircular cap of radius `|dist|`. *)
    | CapFlat    (* Butt cap flush with the endpoint normal. *)
    | CapSquare  (* Square cap extending `|dist|` beyond the endpoint. *)

  (* Corner join style applied between consecutive segments. *)
  datatype join_style =
      JoinRound         (* Circular arc join of radius `|dist|`. *)
    | JoinMitre of real (* Mitred corner clamped at mitre-limit ratio. *)
    | JoinBevel         (* Straight bevel join connecting segment offsets. *)

  (* Buffer configuration parameters. *)
  type params = {
    quadrantSegments : int,
    cap : cap_style,
    join : join_style,
    singleSided : bool
  }

  (* Default buffer parameters (`quadrantSegments = 8`, `CapRound`, `JoinRound`, `singleSided = false`).

     Example: `#quadrantSegments defaultParams = 8` *)
  val defaultParams : params

  (* `buffer (dist, g)` computes the planar buffer of `g` at distance `dist` using `defaultParams`.

     Positive distances expand geometries; negative distances erode polygons.

     Raises: `GisError.GisError` with `InvalidGeometry` or `LimitExceeded`.

     Example: `Real.abs (GeoTopo.area (buffer (1.0, Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))")) - (12.0 + Math.pi)) < 0.1` *)
  val buffer : real * GeoGeom.t -> GeoGeom.t

  (* `bufferWith (ps, dist, g)` computes the planar buffer of `g` using explicit parameters `ps`.

     Raises: `GisError.GisError` with `InvalidGeometry` or `LimitExceeded`.

     Example: `Real.abs (GeoTopo.area (bufferWith ({quadrantSegments = 4, cap = CapFlat, join = JoinBevel, singleSided = false}, 1.0, Wkt.fromString "LINESTRING (0 0, 3 0)")) - 6.0) < 1.0e~9` *)
  val bufferWith : params * real * GeoGeom.t -> GeoGeom.t

  (* `bufferWithLimits lim (ps, dist, g)` computes the buffer under explicit resource limits `lim`.

     Raises: `GisError.GisError` with `InvalidGeometry` or `LimitExceeded`. *)
  val bufferWithLimits : GisLimits.limits -> params * real * GeoGeom.t -> GeoGeom.t
end
