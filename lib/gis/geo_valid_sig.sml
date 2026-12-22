(* OGC validity checking with witness diagnostics, geometry repair,
   polyline/polygon simplification, and segmentization for `lib/gis`.

   Area: Geospatial and GIS

   See also: `GEO_GEOM`, `GEO_TOPO`, `GEO_OVERLAY` *)
signature GEO_VALID =
sig
  (* Detailed classification of OGC Simple Features validity status. *)
  datatype invalid_reason =
      Valid                 (* Geometry satisfies all OGC Simple Features validity rules. *)
    | NonFiniteCoord        (* Contains `NaN` or infinite coordinate values. *)
    | TooFewPoints          (* Line or ring has too few coordinates. *)
    | UnclosedRing          (* Polygon ring start and end coordinates differ. *)
    | RepeatedPoint         (* Polygon ring collapses due to repeated vertices. *)
    | RingSelfIntersection  (* A single polygon ring crosses or touches itself. *)
    | SelfIntersection      (* Distinct rings or parts cross or overlap illegally. *)
    | HoleOutsideShell      (* Polygon hole extends outside its exterior ring. *)
    | NestedHoles           (* One polygon hole lies inside another hole. *)
    | NestedShells          (* One MultiPolygon shell lies inside another polygon interior. *)
    | DisconnectedInterior  (* Holes pinch a polygon interior into disconnected regions. *)

  (* Structured validity report with diagnostic message and optional witness coordinate. *)
  type validity = {
    valid : bool,
    reason : invalid_reason,
    message : string,
    witness : GeoGeom.coord option
  }

  (* ---- Validity inspection and repair ---- *)

  (* `reasonName r` returns the canonical constructor name of `r`.

     Example: `reasonName Valid = "Valid"` *)
  val reasonName : invalid_reason -> string

  (* `isValid g` returns `true` iff `g` is a valid OGC Simple Features geometry.

     Example: `isValid (Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))")` *)
  val isValid : GeoGeom.t -> bool

  (* `isValidDetail g` validates `g` and returns `{valid, reason, message, witness}`.

     Example: `not (#valid (isValidDetail (Wkt.fromString "POLYGON ((0 0, 2 2, 2 0, 0 2, 0 0))")))` *)
  val isValidDetail : GeoGeom.t -> validity

  (* `makeValid g` repairs invalid geometry `g` into a valid `GeoGeom.t` preserving SRID.

     Example: `isValid (makeValid (Wkt.fromString "POLYGON ((0 0, 2 2, 2 0, 0 2, 0 0))"))` *)
  val makeValid : GeoGeom.t -> GeoGeom.t

  (* ---- Simplification and densification ---- *)

  (* `simplifyDouglasPeucker (tol, g)` simplifies `g` with perpendicular distance tolerance `tol`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `tol < 0.0` or non-finite.

     Example: `GeoGeom.coordCount (simplifyDouglasPeucker (0.5, Wkt.fromString "LINESTRING (0 0, 1 0.1, 2 0)")) = 2` *)
  val simplifyDouglasPeucker : real * GeoGeom.t -> GeoGeom.t

  (* `simplifyVisvalingam (minArea, g)` simplifies `g` by Visvalingam-Whyatt effective area `minArea`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `minArea < 0.0` or non-finite.

     Example: `GeoGeom.coordCount (simplifyVisvalingam (0.5, Wkt.fromString "LINESTRING (0 0, 1 0.2, 2 0)")) = 2` *)
  val simplifyVisvalingam : real * GeoGeom.t -> GeoGeom.t

  (* `simplifyPreserveTopology (tol, g)` simplifies `g` within `tol` while preserving topology.

     Raises: `GisError.GisError` with `InvalidGeometry` if `tol < 0.0` or non-finite.

     Example: `isValid (simplifyPreserveTopology (0.5, Wkt.fromString "POLYGON ((0 0, 2 0.1, 4 0, 4 4, 0 4, 0 0))"))` *)
  val simplifyPreserveTopology : real * GeoGeom.t -> GeoGeom.t

  (* `segmentize (maxSegLen, g)` subdivides every segment longer than `maxSegLen`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `maxSegLen <= 0.0` or non-finite.

     Example: `GeoGeom.coordCount (segmentize (1.0, Wkt.fromString "LINESTRING (0 0, 3 0)")) = 4` *)
  val segmentize : real * GeoGeom.t -> GeoGeom.t
end
