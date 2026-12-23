(* Unit-sphere S^2 spherical geometry, exact predicates, regions, and boolean
   algebra engine for `lib/gis`.

   Area: Geospatial and GIS

   See also: `GEO_GEOM`, `GIS_ERROR` *)
signature GEO_SPHERE =
sig
  (* ---- Types and constants ---- *)

  (* A unit vector `{x, y, z}` on the unit sphere `S^2` (`x^2 + y^2 + z^2 = 1`). *)
  type s2_point = {x : real, y : real, z : real}

  (* A spherical cap defined by a unit axis and chordal height `1 - cos(r)`. *)
  type s2_cap

  (* An antimeridian-aware latitude-longitude rectangle on `S^2`. *)
  type s2_lat_lng_rect

  (* Alias for `s2_lat_lng_rect`. *)
  type s2_rect = s2_lat_lng_rect

  (* A simple closed counter-clockwise great-circle loop on `S^2`. *)
  type s2_loop

  (* A spherical polygon supporting nested shells, holes, poles, and the antimeridian. *)
  type s2_polygon

  (* WGS84 authalic sphere radius in meters (`6371008.7714`).

     Example: `Real.== (GeoSphere.earthAuthalicRadius, 6371008.7714)` *)
  val earthAuthalicRadius : real

  (* ---- Unit-sphere points and vector operations ---- *)

  (* `normalize v` scales non-zero finite vector `v` to unit length on `S^2`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `v` is zero or non-finite.

     Example: `Real.== (#x (GeoSphere.normalize {x = 3.0, y = 0.0, z = 0.0}), 1.0)` *)
  val normalize : {x : real, y : real, z : real} -> s2_point

  (* `fromLonLatDeg (lonDeg, latDeg)` maps degrees `(lon, lat)` onto `S^2`.

     Raises: `GisError.GisError` with `InvalidGeometry` on non-finite coordinates or `|latDeg| > 90.0`.

     Example: `Real.== (#z (GeoSphere.fromLonLatDeg (0.0, 90.0)), 1.0)` *)
  val fromLonLatDeg : real * real -> s2_point

  (* `toLonLatDeg p` converts unit-sphere point `p` to `(lonDeg, latDeg)`.

     Example: `let val (lon, lat) = GeoSphere.toLonLatDeg (GeoSphere.fromLonLatDeg (0.0, 90.0)) in Real.== (lon, 0.0) andalso Real.== (lat, 90.0) end` *)
  val toLonLatDeg : s2_point -> real * real

  (* `fromLonLatRad (lonRad, latRad)` maps radians `(lon, lat)` onto `S^2`.

     Raises: `GisError.GisError` with `InvalidGeometry` on non-finite coordinates or `|latRad| > pi/2`. *)
  val fromLonLatRad : real * real -> s2_point

  (* `toLonLatRad p` converts unit-sphere point `p` to `(lonRad, latRad)`. *)
  val toLonLatRad : s2_point -> real * real

  (* `dot (a, b)` computes the 3D dot product `a.x * b.x + a.y * b.y + a.z * b.z`.

     Example: `Real.== (GeoSphere.dot (GeoSphere.fromLonLatDeg (0.0, 0.0), GeoSphere.fromLonLatDeg (90.0, 0.0)), 0.0)` *)
  val dot : s2_point * s2_point -> real

  (* `cross (a, b)` computes the 3D cross product `a x b`.

     Example: `Real.== (#z (GeoSphere.cross (GeoSphere.fromLonLatDeg (0.0, 0.0), GeoSphere.fromLonLatDeg (90.0, 0.0))), 1.0)` *)
  val cross : s2_point * s2_point -> {x : real, y : real, z : real}

  (* `angleRad (a, b)` computes the great-circle angle in `[0, pi]` between `a` and `b`.

     Uses `2 * atan2(|a - b|, |a + b|)` for accuracy at both tiny and antipodal separations.

     Example: `Real.abs (GeoSphere.angleRad (GeoSphere.fromLonLatDeg (0.0, 0.0), GeoSphere.fromLonLatDeg (0.0, 90.0)) - Math.pi / 2.0) < 1.0e~12` *)
  val angleRad : s2_point * s2_point -> real

  (* `pointEqual (a, b)` tests exact `Real.==` equality of all three coordinates. *)
  val pointEqual : s2_point * s2_point -> bool

  (* `pointApproxEqual eps (a, b)` tests `angleRad (a, b) <= eps`. *)
  val pointApproxEqual : real -> s2_point * s2_point -> bool

  (* `interpolate t (a, b)` interpolates along the great-circle arc from `a` to `b` at fraction `t`. *)
  val interpolate : real -> s2_point * s2_point -> s2_point

  (* ---- Exact S^2 predicates and edge operations ---- *)

  (* `s2Sign (a, b, c)` returns the exact orientation `~1`, `0`, or `1` of `(a, b, c)`.

     Uses an adaptive floating-point filter with exact `IntInf` determinant fallback
     and Simulation-of-Simplicity symbolic perturbation so distinct points are always
     strictly nonzero and odd permutations always negate the sign.

     Example: `GeoSphere.s2Sign (GeoSphere.fromLonLatDeg (0.0, 0.0), GeoSphere.fromLonLatDeg (90.0, 0.0), GeoSphere.fromLonLatDeg (0.0, 90.0)) = 1` *)
  val s2Sign : s2_point * s2_point * s2_point -> int

  (* `edgeCross (a, b, c, d)` tests whether geodesic edges `(a, b)` and `(c, d)` strictly cross.

     Returns `false` if either edge is degenerate or shares an endpoint.

     Example: `GeoSphere.edgeCross (GeoSphere.fromLonLatDeg (~10.0, 0.0), GeoSphere.fromLonLatDeg (10.0, 0.0), GeoSphere.fromLonLatDeg (0.0, ~10.0), GeoSphere.fromLonLatDeg (0.0, 10.0))` *)
  val edgeCross : s2_point * s2_point * s2_point * s2_point -> bool

  (* `edgeOrVertexCross (a, b, c, d)` tests geodesic crossing including shared-endpoint parity. *)
  val edgeOrVertexCross : s2_point * s2_point * s2_point * s2_point -> bool

  (* `edgeIntersection (a, b, c, d)` returns the unit-sphere crossing of `(a, b)` and `(c, d)`.

     Returns `NONE` when `edgeCross (a, b, c, d)` is `false`. *)
  val edgeIntersection : s2_point * s2_point * s2_point * s2_point -> s2_point option

  (* `pointToEdgeDistanceRad (p, (a, b))` computes the spherical distance from `p` to edge `(a, b)`. *)
  val pointToEdgeDistanceRad : s2_point * (s2_point * s2_point) -> real

  (* `edgeDistanceRad ((a, b), (c, d))` computes the minimum spherical distance between two edges. *)
  val edgeDistanceRad : (s2_point * s2_point) * (s2_point * s2_point) -> real

  (* ---- Spherical caps ---- *)

  (* The empty spherical cap containing no points.

     Example: `GeoSphere.capIsEmpty GeoSphere.emptyCap` *)
  val emptyCap : s2_cap

  (* The full spherical cap covering all of `S^2` (`4 * pi` steradians).

     Example: `GeoSphere.capIsFull GeoSphere.fullCap` *)
  val fullCap : s2_cap

  (* `capFromAxisHeight (axis, height)` constructs a cap with chordal height `1 - cos(r)`. *)
  val capFromAxisHeight : s2_point * real -> s2_cap

  (* `capFromAxisAngle (axis, angleRad)` constructs a cap of angular radius `angleRad`. *)
  val capFromAxisAngle : s2_point * real -> s2_cap

  (* `capFromAxisArea (axis, areaSr)` constructs a cap enclosing `areaSr` steradians. *)
  val capFromAxisArea : s2_point * real -> s2_cap

  (* `capAxis cap` returns the unit center axis of `cap`. *)
  val capAxis : s2_cap -> s2_point

  (* `capHeight cap` returns the chordal height of `cap` (`< 0` empty, `>= 2` full). *)
  val capHeight : s2_cap -> real

  (* `capRadiusRad cap` returns the angular radius in `[0, pi]` (`< 0` when empty). *)
  val capRadiusRad : s2_cap -> real

  (* `capIsEmpty cap` returns `true` iff `cap` is empty. *)
  val capIsEmpty : s2_cap -> bool

  (* `capIsFull cap` returns `true` iff `cap` covers all of `S^2`. *)
  val capIsFull : s2_cap -> bool

  (* `capContains (cap, p)` tests whether `p` lies in or on `cap`.

     Example: `GeoSphere.capContains (GeoSphere.capFromAxisAngle (GeoSphere.fromLonLatDeg (0.0, 90.0), 0.2), GeoSphere.fromLonLatDeg (45.0, 85.0))` *)
  val capContains : s2_cap * s2_point -> bool

  (* `capContainsCap (a, b)` tests whether cap `a` completely encloses cap `b`. *)
  val capContainsCap : s2_cap * s2_cap -> bool

  (* `capIntersects (a, b)` tests whether caps `a` and `b` share any point. *)
  val capIntersects : s2_cap * s2_cap -> bool

  (* `capAddPoint (cap, p)` expands `cap` minimally to include point `p`. *)
  val capAddPoint : s2_cap * s2_point -> s2_cap

  (* `capExpand (cap, angleRad)` widens the radius of a non-empty `cap` by `angleRad`. *)
  val capExpand : s2_cap * real -> s2_cap

  (* `capAreaSteradians cap` computes the solid-angle area of `cap` in `[0, 4 * pi]`. *)
  val capAreaSteradians : s2_cap -> real

  (* `capGetRectBound cap` computes an enclosing `s2_lat_lng_rect` for `cap`. *)
  val capGetRectBound : s2_cap -> s2_lat_lng_rect

  (* ---- Latitude-longitude rectangles ---- *)

  (* The empty latitude-longitude rectangle.

     Example: `GeoSphere.rectIsEmpty GeoSphere.emptyRect` *)
  val emptyRect : s2_lat_lng_rect

  (* The full sphere latitude-longitude rectangle `[-180, 180] x [-90, 90]`.

     Example: `GeoSphere.rectIsFull GeoSphere.fullRect` *)
  val fullRect : s2_lat_lng_rect

  (* `rectFromDeg {loLon, loLat, hiLon, hiLat}` creates an antimeridian-aware rect in degrees.

     When `loLon > hiLon`, the longitude interval wraps across the antimeridian.

     Raises: `GisError.GisError` with `InvalidGeometry` on non-finite coordinates or `|lat| > 90`.

     Example: `GeoSphere.rectIsInverted (GeoSphere.rectFromDeg {loLon = 170.0, loLat = ~20.0, hiLon = ~170.0, hiLat = ~15.0})` *)
  val rectFromDeg : {loLon : real, loLat : real, hiLon : real, hiLat : real} -> s2_lat_lng_rect

  (* `rectFromRad {loLon, loLat, hiLon, hiLat}` creates an antimeridian-aware rect in radians.

     Raises: `GisError.GisError` with `InvalidGeometry` on non-finite coordinates or `|lat| > pi/2`. *)
  val rectFromRad : {loLon : real, loLat : real, hiLon : real, hiLat : real} -> s2_lat_lng_rect

  (* `rectBoundsDeg r` returns `{loLon, loLat, hiLon, hiLat}` in degrees. *)
  val rectBoundsDeg : s2_lat_lng_rect -> {loLon : real, loLat : real, hiLon : real, hiLat : real}

  (* `rectBoundsRad r` returns `{loLon, loLat, hiLon, hiLat}` in radians. *)
  val rectBoundsRad : s2_lat_lng_rect -> {loLon : real, loLat : real, hiLon : real, hiLat : real}

  (* `rectIsEmpty r` returns `true` iff `r` is empty. *)
  val rectIsEmpty : s2_lat_lng_rect -> bool

  (* `rectIsFull r` returns `true` iff `r` covers the entire sphere. *)
  val rectIsFull : s2_lat_lng_rect -> bool

  (* `rectIsInverted r` returns `true` iff `r` crosses the antimeridian (`loLon > hiLon`). *)
  val rectIsInverted : s2_lat_lng_rect -> bool

  (* `rectContains (r, p)` tests whether `p` lies inside or on `r`.

     Example: `GeoSphere.rectContains (GeoSphere.rectFromDeg {loLon = 170.0, loLat = ~20.0, hiLon = ~170.0, hiLat = ~15.0}, GeoSphere.fromLonLatDeg (179.0, ~18.0))` *)
  val rectContains : s2_lat_lng_rect * s2_point -> bool

  (* `rectContainsLatLonDeg (r, (lonDeg, latDeg))` tests degree coordinates against `r`. *)
  val rectContainsLatLonDeg : s2_lat_lng_rect * (real * real) -> bool

  (* `rectContainsRect (a, b)` tests whether rectangle `a` completely encloses `b`. *)
  val rectContainsRect : s2_lat_lng_rect * s2_lat_lng_rect -> bool

  (* `rectIntersects (a, b)` tests whether rectangles `a` and `b` overlap or touch. *)
  val rectIntersects : s2_lat_lng_rect * s2_lat_lng_rect -> bool

  (* `rectAreaSteradians r` computes the exact spherical area of `r` in steradians. *)
  val rectAreaSteradians : s2_lat_lng_rect -> real

  (* `rectCenter r` returns the center point of a non-empty rectangle `r`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `r` is empty. *)
  val rectCenter : s2_lat_lng_rect -> s2_point

  (* `rectExpand (r, p)` expands `r` to include unit-sphere point `p`. *)
  val rectExpand : s2_lat_lng_rect * s2_point -> s2_lat_lng_rect

  (* `rectUnion (a, b)` computes the minimal rectangle containing both `a` and `b`. *)
  val rectUnion : s2_lat_lng_rect * s2_lat_lng_rect -> s2_lat_lng_rect

  (* `rectGetCapBound r` computes an enclosing `s2_cap` for `r`. *)
  val rectGetCapBound : s2_lat_lng_rect -> s2_cap

  (* ---- Spherical loops ---- *)

  (* `loopFromPoints pts` builds a spherical loop from a cycle of unit-sphere vertices.

     Interior lies to the left of directed edges. Deduplicates consecutive identical
     vertices and raises `GisError.InvalidGeometry` if fewer than 3 vertices remain.

     Raises: `GisError.GisError` with `InvalidGeometry` if degenerate. *)
  val loopFromPoints : s2_point vector -> s2_loop

  (* `loopVertices loop` returns the vertices of `loop` without closing duplicate. *)
  val loopVertices : s2_loop -> s2_point vector

  (* `loopVertexCount loop` returns the number of vertices in `loop`. *)
  val loopVertexCount : s2_loop -> int

  (* `loopAreaSteradians loop` computes the spherical area of `loop` in `[0, 4 * pi]`. *)
  val loopAreaSteradians : s2_loop -> real

  (* `loopLengthRadians loop` computes the perimeter of `loop` in radians. *)
  val loopLengthRadians : s2_loop -> real

  (* `loopContainsPoint (loop, p)` tests whether `p` is inside `loop` via exact `s2Sign` ray-casting. *)
  val loopContainsPoint : s2_loop * s2_point -> bool

  (* `loopIsHole loop` returns `true` when `loop` encloses more than one hemisphere (`area > 2 * pi`). *)
  val loopIsHole : s2_loop -> bool

  (* `loopInvert loop` reverses the vertex order of `loop` to represent its complement. *)
  val loopInvert : s2_loop -> s2_loop

  (* `loopNormalize loop` ensures `loop` encloses at most one hemisphere (`area <= 2 * pi`). *)
  val loopNormalize : s2_loop -> s2_loop

  (* `loopGetRectBound loop` computes a tight enclosing `s2_lat_lng_rect` for `loop`. *)
  val loopGetRectBound : s2_loop -> s2_lat_lng_rect

  (* `loopGetCapBound loop` computes an enclosing `s2_cap` for `loop`. *)
  val loopGetCapBound : s2_loop -> s2_cap

  (* ---- Spherical polygons and boolean algebra ---- *)

  (* The empty spherical polygon (`0.0` steradians).

     Example: `GeoSphere.polygonIsEmpty GeoSphere.emptyPolygon` *)
  val emptyPolygon : s2_polygon

  (* The full spherical polygon covering all of `S^2` (`4 * pi` steradians).

     Example: `GeoSphere.polygonIsFull GeoSphere.fullPolygon` *)
  val fullPolygon : s2_polygon

  (* `polygonIsEmpty p` returns `true` iff `p` is the empty polygon. *)
  val polygonIsEmpty : s2_polygon -> bool

  (* `polygonIsFull p` returns `true` iff `p` covers all of `S^2`. *)
  val polygonIsFull : s2_polygon -> bool

  (* `fromLoops ls` assembles nested spherical loops into an `s2_polygon`.

     Supports both all-CCW loops (computing nesting depth automatically) and
     already-oriented shell-CCW / hole-CW loops. *)
  val fromLoops : s2_loop vector -> s2_polygon

  (* `loops poly` returns the oriented loops of `poly` (shells CCW, holes CW). *)
  val loops : s2_polygon -> s2_loop vector

  (* `fromGeoGeom g` converts an areal `GeoGeom.t` (lon/lat degrees) to an `s2_polygon`.

     Raises: `GisError.GisError` with `InvalidGeometry` on non-empty Point or LineString geometries. *)
  val fromGeoGeom : GeoGeom.t -> s2_polygon

  (* `toGeoGeom poly` converts an `s2_polygon` to a `GeoGeom.t` (`SRID = SOME 4326`, lon/lat degrees). *)
  val toGeoGeom : s2_polygon -> GeoGeom.t

  (* `containsPoint (poly, p)` tests whether unit-sphere point `p` lies inside `poly`. *)
  val containsPoint : s2_polygon * s2_point -> bool

  (* `intersects (a, b)` tests whether spherical polygons `a` and `b` share any interior or boundary point. *)
  val intersects : s2_polygon * s2_polygon -> bool

  (* `areaSteradians poly` computes the exact spherical area of `poly` in `[0, 4 * pi]`. *)
  val areaSteradians : s2_polygon -> real

  (* `areaSqMeters radiusMeters poly` scales `areaSteradians poly` by `radiusMeters^2`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `radiusMeters < 0.0` or non-finite. *)
  val areaSqMeters : real -> s2_polygon -> real

  (* `lengthRadians poly` returns the total boundary perimeter of `poly` in radians. *)
  val lengthRadians : s2_polygon -> real

  (* `distanceRad (a, b)` computes the minimum spherical distance in radians between `a` and `b`. *)
  val distanceRad : s2_polygon * s2_polygon -> real

  (* `densify maxEdgeRad poly` subdivides great-circle edges exceeding `maxEdgeRad` radians.

     Raises: `GisError.GisError` with `InvalidGeometry` if `maxEdgeRad <= 0.0` or non-finite. *)
  val densify : real -> s2_polygon -> s2_polygon

  (* `bufferRad radiusRad poly` computes the spherical Minkowski buffer (positive) or erosion (negative).

     Raises: `GisError.GisError` with `InvalidGeometry` if `radiusRad` is non-finite. *)
  val bufferRad : real -> s2_polygon -> s2_polygon

  (* `centroid poly` computes the unit-sphere area centroid of `poly`, or `NONE` if empty or balanced. *)
  val centroid : s2_polygon -> s2_point option

  (* `complement poly` computes `S^2 \ poly`. *)
  val complement : s2_polygon -> s2_polygon

  (* `union (a, b)` computes the exact spherical boolean union `a U b`. *)
  val union : s2_polygon * s2_polygon -> s2_polygon

  (* `intersection (a, b)` computes the exact spherical boolean intersection `a /\ b`. *)
  val intersection : s2_polygon * s2_polygon -> s2_polygon

  (* `difference (a, b)` computes the exact spherical boolean difference `a \ b`. *)
  val difference : s2_polygon * s2_polygon -> s2_polygon

  (* `symDifference (a, b)` computes the exact spherical boolean symmetric difference `a ^ b`. *)
  val symDifference : s2_polygon * s2_polygon -> s2_polygon

  (* `unionAll polys` computes the cascaded spherical union of a list of polygons. *)
  val unionAll : s2_polygon list -> s2_polygon
end
