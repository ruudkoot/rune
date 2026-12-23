(* Immutable OGC Simple Features 1.2.1 geometry model, bounding boxes, and
   curve linearization helpers for `lib/gis`.

   Area: Geospatial and GIS

   See also: `GIS_ERROR`, `WKT`, `WKB` *)
signature GEO_GEOM =
sig
  (* Coordinate dimensionality tag across 2D, 3D, measured, and 4D coordinates. *)
  datatype dim =
      XY    (* Planar or geographic 2D `(x, y)`. *)
    | XYZ   (* 3D `(x, y, z)` with elevation. *)
    | XYM   (* Measured 2D `(x, y, m)`. *)
    | XYZM  (* 3D measured `(x, y, z, m)`. *)

  (* A coordinate tuple supporting optional elevation `z` and linear measure `m`. *)
  type coord = {
    x : real,
    y : real,
    z : real option,
    m : real option
  }

  (* An axis-aligned 2D bounding box `[minX, maxX] x [minY, maxY]`. *)
  type bbox = {
    minX : real,
    minY : real,
    maxX : real,
    maxY : real
  }

  (* OGC Simple Features 1.2.1 linear geometry payload (with `EMPTY` variants). *)
  datatype geom =
      Point of coord option
    | LineString of coord vector
    | Polygon of {exterior : coord vector, holes : coord vector vector} option
    | MultiPoint of coord vector
    | MultiLineString of coord vector vector
    | MultiPolygon of {exterior : coord vector, holes : coord vector vector} vector
    | GeometryCollection of geom vector

  (* A top-level geospatial geometry with optional SRID, declared dimension, and payload. *)
  type t = {
    srid : int option,
    dim : dim,
    geom : geom
  }

  (* A geospatial feature pairing an optional identifier and geometry with string properties. *)
  type feature = {
    id : string option,
    geometry : t option,
    props : (string * string) list
  }

  (* ---- Coordinate constructors and inspection ---- *)

  (* `xy (x, y)` constructs a 2D coordinate `{x, y, z = NONE, m = NONE}`.

     Example: `Real.== (#x (GeoGeom.xy (1.0, 2.0)), 1.0)` *)
  val xy : real * real -> coord

  (* `xyz (x, y, z)` constructs a 3D coordinate `{x, y, z = SOME z, m = NONE}`.

     Example: `isSome (#z (GeoGeom.xyz (1.0, 2.0, 3.0)))` *)
  val xyz : real * real * real -> coord

  (* `xym (x, y, m)` constructs a measured 2D coordinate `{x, y, z = NONE, m = SOME m}`.

     Example: `isSome (#m (GeoGeom.xym (1.0, 2.0, 4.0)))` *)
  val xym : real * real * real -> coord

  (* `xyzm (x, y, z, m)` constructs a 4D coordinate `{x, y, z = SOME z, m = SOME m}`.

     Example: `GeoGeom.coordDim (GeoGeom.xyzm (1.0, 2.0, 3.0, 4.0)) = GeoGeom.XYZM` *)
  val xyzm : real * real * real * real -> coord

  (* `coordDim c` returns the coordinate dimensionality inferred from `z` and `m` presence.

     Example: `GeoGeom.coordDim (GeoGeom.xy (0.0, 0.0)) = GeoGeom.XY` *)
  val coordDim : coord -> dim

  (* `hasZ d` returns `true` when dimension `d` includes elevation `z`.

     Example: `GeoGeom.hasZ GeoGeom.XYZ andalso not (GeoGeom.hasZ GeoGeom.XYM)` *)
  val hasZ : dim -> bool

  (* `hasM d` returns `true` when dimension `d` includes measure `m`.

     Example: `GeoGeom.hasM GeoGeom.XYM andalso not (GeoGeom.hasM GeoGeom.XYZ)` *)
  val hasM : dim -> bool

  (* `dimComponents d` returns the scalar count (`2`, `3`, or `4`) for `d`.

     Example: `GeoGeom.dimComponents GeoGeom.XYZM = 4` *)
  val dimComponents : dim -> int

  (* `isFiniteCoord c` returns `true` iff `x`, `y`, and any present `z`/`m` are finite reals.

     Example: `GeoGeom.isFiniteCoord (GeoGeom.xy (10.0, ~20.0))` *)
  val isFiniteCoord : coord -> bool

  (* `coordEqual (a, b)` tests exact `Real.==` equality across all fields of `a` and `b`. *)
  val coordEqual : coord * coord -> bool

  (* `coordApproxEqual eps (a, b)` returns `true` when all components of `a` and `b` match within `eps`. *)
  val coordApproxEqual : real -> coord * coord -> bool

  (* `toGeom2dPoint c` converts `c` to a 2D `Geom2d.point`.

     Example: `Real.== (#x (GeoGeom.toGeom2dPoint (GeoGeom.xy (3.0, 4.0))), 3.0)` *)
  val toGeom2dPoint : coord -> Geom2d.point

  (* `fromGeom2dPoint p` converts a `Geom2d.point` to a 2D `GeoGeom.coord`.

     Example: `Real.== (#y (GeoGeom.fromGeom2dPoint {x = 3.0, y = 4.0}), 4.0)` *)
  val fromGeom2dPoint : Geom2d.point -> coord

  (* ---- Geometry constructors and queries ---- *)

  (* `empty d g` wraps geometry payload `g` with `srid = NONE` and dimension `d`.

     Example: `GeoGeom.isEmpty (GeoGeom.empty GeoGeom.XY (GeoGeom.Point NONE))` *)
  val empty : dim -> geom -> t

  (* `make srid d g` constructs a geometry value `{srid = srid, dim = d, geom = g}`. *)
  val make : int option -> dim -> geom -> t

  (* `point c` constructs a `Point (SOME c)` geometry inferring `dim` from `c`.

     Example: `GeoGeom.geomTypeName (GeoGeom.point (GeoGeom.xy (1.0, 2.0))) = "Point"` *)
  val point : coord -> t

  (* `lineString cs` constructs a `LineString cs` geometry inferring `dim` from `cs`. *)
  val lineString : coord vector -> t

  (* `polygon r` constructs a non-empty `Polygon` from exterior and hole rings. *)
  val polygon : {exterior : coord vector, holes : coord vector vector} -> t

  (* `multiPoint cs` constructs a `MultiPoint cs` geometry. *)
  val multiPoint : coord vector -> t

  (* `multiLineString ls` constructs a `MultiLineString ls` geometry. *)
  val multiLineString : coord vector vector -> t

  (* `multiPolygon ps` constructs a `MultiPolygon ps` geometry. *)
  val multiPolygon : {exterior : coord vector, holes : coord vector vector} vector -> t

  (* `geometryCollection gs` builds a `GeometryCollection` from geometries `gs`. *)
  val geometryCollection : t vector -> t

  (* `geomIsEmpty g` returns `true` iff payload `g` contains no coordinates. *)
  val geomIsEmpty : geom -> bool

  (* `isEmpty g` returns `true` iff `g` is empty (including empty collections).

     Example: `GeoGeom.isEmpty (GeoGeom.lineString (Vector.fromList []))` *)
  val isEmpty : t -> bool

  (* `geomTypeName g` returns the OGC type name (`"Point"`, `"LineString"`, etc.) of `g`.

     Example: `GeoGeom.geomTypeName (GeoGeom.multiPoint (Vector.fromList [])) = "MultiPoint"` *)
  val geomTypeName : t -> string

  (* `coordCount g` counts the total number of coordinates stored in `g`. *)
  val coordCount : t -> int

  (* `ringCount g` counts the total number of polygon rings in `g`. *)
  val ringCount : t -> int

  (* `partCount g` counts the top-level sub-parts (1 for non-empty atomic types, collection size for multi/collection). *)
  val partCount : t -> int

  (* `toPoints g` flattens all coordinates in `g` in traversal order. *)
  val toPoints : t -> coord vector

  (* ---- Bounding boxes ---- *)

  (* `envelope g` computes the tight 2D bounding box of finite coordinates in `g`, or `NONE` if empty.

     Example: `case GeoGeom.envelope (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (1.0, 4.0), GeoGeom.xy (3.0, 2.0)])) of SOME b => Real.== (#minX b, 1.0) andalso Real.== (#maxY b, 4.0) | NONE => false` *)
  val envelope : t -> bbox option

  (* `bboxFromCoords cs` computes the tight bounding box of finite coordinates in `cs`. *)
  val bboxFromCoords : coord vector -> bbox option

  (* `bboxIntersects (a, b)` returns `true` iff bounding boxes `a` and `b` overlap or touch.

     Example: `GeoGeom.bboxIntersects ({minX = 0.0, minY = 0.0, maxX = 2.0, maxY = 2.0}, {minX = 2.0, minY = 1.0, maxX = 4.0, maxY = 3.0})` *)
  val bboxIntersects : bbox * bbox -> bool

  (* `bboxContains (a, b)` returns `true` iff bounding box `a` completely encloses `b`. *)
  val bboxContains : bbox * bbox -> bool

  (* `bboxContainsCoord (b, c)` returns `true` iff coordinate `c` lies inside or on `b`. *)
  val bboxContainsCoord : bbox * coord -> bool

  (* `bboxExpand (b, c)` expands `b` to include coordinate `c`. *)
  val bboxExpand : bbox * coord -> bbox

  (* `bboxUnion (a, b)` returns the smallest bounding box containing both `a` and `b`. *)
  val bboxUnion : bbox * bbox -> bbox

  (* `bboxToGeom2d b` converts `b` to a `Geom2d.box`. *)
  val bboxToGeom2d : bbox -> Geom2d.box

  (* `bboxFromGeom2d b` converts a `Geom2d.box` to `GeoGeom.bbox`. *)
  val bboxFromGeom2d : Geom2d.box -> bbox

  (* ---- Transformations and normalization ---- *)

  (* `withSrid srid g` replaces the SRID metadata of `g`.

     Example: `#srid (GeoGeom.withSrid (SOME 4326) (GeoGeom.point (GeoGeom.xy (0.0, 0.0)))) = SOME 4326` *)
  val withSrid : int option -> t -> t

  (* `transformCoords f g` applies `f` to every coordinate in `g`. *)
  val transformCoords : (coord -> coord) -> t -> t

  (* `force2d g` strips `z` and `m` coordinates from `g` and sets `dim = XY`. *)
  val force2d : t -> t

  (* `force3d defaultZ g` ensures every coordinate has `z`, setting missing `z` to `defaultZ`. *)
  val force3d : real -> t -> t

  (* `forceDim d g` coerces all coordinates in `g` to match dimension `d` (filling `0.0` where needed). *)
  val forceDim : dim -> t -> t

  (* `reverse g` reverses vertex order of lines and polygon rings in `g`. *)
  val reverse : t -> t

  (* `normalize g` canonicalizes ring orientations (CCW exterior, CW holes), start vertices, line direction, and part order. *)
  val normalize : t -> t

  (* `equalsExact eps (a, b)` tests structural, SRID, dim, and coordinate equality within tolerance `eps`. *)
  val equalsExact : real -> t * t -> bool

  (* ---- ISO curve linearization ---- *)

  (* `linearizeArc {p0, p1, p2, segmentsPerQuadrant, tolerance}` tessellates a 3-point circular arc into a polyline.

     Handles full circles when `p0 = p2` and degenerates cleanly on collinear points.

     Example: `Vector.length (GeoGeom.linearizeArc {p0 = GeoGeom.xy (1.0, 0.0), p1 = GeoGeom.xy (0.0, 1.0), p2 = GeoGeom.xy (~1.0, 0.0), segmentsPerQuadrant = 8, tolerance = NONE}) >= 9` *)
  val linearizeArc : {
    p0 : coord,
    p1 : coord,
    p2 : coord,
    segmentsPerQuadrant : int,
    tolerance : real option
  } -> coord vector

  (* `linearizeCircle {center, radius, segments}` generates a closed CCW polygon ring approximating a circle.

     Example: `Vector.length (GeoGeom.linearizeCircle {center = GeoGeom.xy (0.0, 0.0), radius = 1.0, segments = 16}) = 17` *)
  val linearizeCircle : {
    center : coord,
    radius : real,
    segments : int
  } -> coord vector
end
