(* Planar GEOS/JTS DE-9IM topological predicates, spatial metrics,
   linear referencing, hulls, Delaunay, Voronoi, and bounding shapes for `lib/gis`.

   Area: Geospatial and GIS

   See also: `GEO_GEOM`, `GEO_PREPARED`, `GEOM2D_MESH` *)
signature GEO_TOPO =
sig
  (* Dimension entry in a DE-9IM 3x3 intersection matrix. *)
  datatype dim_entry =
      DimF  (* Empty intersection (`F`). *)
    | Dim0  (* 0-dimensional point intersection (`0`). *)
    | Dim1  (* 1-dimensional curve intersection (`1`). *)
    | Dim2  (* 2-dimensional area intersection (`2`). *)

  (* 3x3 DE-9IM intersection matrix over Interior (`i`), Boundary (`b`), and Exterior (`e`). *)
  type de9im = {
    ii : dim_entry, ib : dim_entry, ie : dim_entry,
    bi : dim_entry, bb : dim_entry, be : dim_entry,
    ei : dim_entry, eb : dim_entry, ee : dim_entry
  }

  (* ---- DE-9IM and OGC named predicates ---- *)

  (* `dimEntryToChar d` converts a DE-9IM entry to `'F'`, `'0'`, `'1'`, or `'2'`.

     Example: `dimEntryToChar Dim2 = #"2"` *)
  val dimEntryToChar : dim_entry -> char

  (* `relateToString m` formats a DE-9IM matrix as a 9-character row-major string.

     Example: `String.size (relateToString (relate (GeoGeom.point (GeoGeom.xy (0.0, 0.0)), GeoGeom.point (GeoGeom.xy (0.0, 0.0))))) = 9` *)
  val relateToString : de9im -> string

  (* `relateMatch (m, pattern)` tests whether matrix `m` matches the 9-character pattern `pattern`.

     Accepts `'F'`, `'T'`, `'*'`, `'0'`, `'1'`, and `'2'`.

     Raises: `GisError.GisError` with `TopologyError` if `pattern` is not a valid 9-character DE-9IM mask.

     Example: `relateMatch (relate (GeoGeom.point (GeoGeom.xy (1.0, 2.0)), GeoGeom.point (GeoGeom.xy (1.0, 2.0))), "0FFFFFFF2")` *)
  val relateMatch : de9im * string -> bool

  (* `relate (a, b)` computes the planar DE-9IM intersection matrix of `a` and `b`.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `relateToString (relate (GeoGeom.point (GeoGeom.xy (0.0, 0.0)), GeoGeom.point (GeoGeom.xy (1.0, 1.0)))) = "FF0FFF0F2"` *)
  val relate : GeoGeom.t * GeoGeom.t -> de9im

  (* `equals (a, b)` returns `true` iff `a` and `b` are topologically equal.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `equals (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0)]), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (2.0, 0.0), GeoGeom.xy (0.0, 0.0)]))` *)
  val equals : GeoGeom.t * GeoGeom.t -> bool

  (* `disjoint (a, b)` returns `true` iff `a` and `b` have no points in common.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `disjoint (GeoGeom.point (GeoGeom.xy (0.0, 0.0)), GeoGeom.point (GeoGeom.xy (1.0, 0.0)))` *)
  val disjoint : GeoGeom.t * GeoGeom.t -> bool

  (* `intersects (a, b)` returns `true` iff `a` and `b` share at least one point.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `intersects (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 2.0)]), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 2.0), GeoGeom.xy (2.0, 0.0)]))` *)
  val intersects : GeoGeom.t * GeoGeom.t -> bool

  (* `touches (a, b)` returns `true` iff `a` and `b` meet only at boundaries with disjoint interiors.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `touches (GeoGeom.point (GeoGeom.xy (0.0, 0.0)), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0)]))` *)
  val touches : GeoGeom.t * GeoGeom.t -> bool

  (* `crosses (a, b)` returns `true` iff interiors cross in lower dimension and each extends outside.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `crosses (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 2.0)]), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 2.0), GeoGeom.xy (2.0, 0.0)]))` *)
  val crosses : GeoGeom.t * GeoGeom.t -> bool

  (* `within (a, b)` returns `true` iff `a` lies inside `b` with non-empty interior intersection.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `within (GeoGeom.point (GeoGeom.xy (1.0, 1.0)), GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 2.0), GeoGeom.xy (0.0, 2.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []})` *)
  val within : GeoGeom.t * GeoGeom.t -> bool

  (* `contains (a, b)` returns `true` iff `b` lies within `a`.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `contains (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 2.0), GeoGeom.xy (0.0, 2.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []}, GeoGeom.point (GeoGeom.xy (1.0, 1.0)))` *)
  val contains : GeoGeom.t * GeoGeom.t -> bool

  (* `overlaps (a, b)` returns `true` iff `a` and `b` share same-dimension interior without containment.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `overlaps (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0)]), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (1.0, 0.0), GeoGeom.xy (3.0, 0.0)]))` *)
  val overlaps : GeoGeom.t * GeoGeom.t -> bool

  (* `covers (a, b)` returns `true` iff every point of `b` lies in the interior or boundary of `a`.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `covers (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0)]), GeoGeom.point (GeoGeom.xy (0.0, 0.0)))` *)
  val covers : GeoGeom.t * GeoGeom.t -> bool

  (* `coveredBy (a, b)` returns `true` iff every point of `a` lies in `b`.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `coveredBy (GeoGeom.point (GeoGeom.xy (0.0, 0.0)), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0)]))` *)
  val coveredBy : GeoGeom.t * GeoGeom.t -> bool

  (* `equalsExact eps (a, b)` tests structural and coordinate equality within `eps` with SRID check.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `equalsExact 1.0e~9 (GeoGeom.point (GeoGeom.xy (1.0, 2.0)), GeoGeom.withSrid (SOME 4326) (GeoGeom.point (GeoGeom.xy (1.0, 2.0))))` *)
  val equalsExact : real -> GeoGeom.t * GeoGeom.t -> bool

  (* ---- Planar metrics and centers ---- *)

  (* `area g` computes the total planar 2D area of all polygons in `g`.

     Example: `Real.abs (area (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (3.0, 0.0), GeoGeom.xy (3.0, 4.0), GeoGeom.xy (0.0, 4.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []}) - 12.0) < 1.0e~12` *)
  val area : GeoGeom.t -> real

  (* `length g` computes the total planar length of lines and polygon ring perimeters in `g`.

     Example: `Real.abs (length (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (3.0, 4.0)])) - 5.0) < 1.0e~12` *)
  val length : GeoGeom.t -> real

  (* `perimeter g` computes the total planar perimeter of all polygon rings in `g`.

     Example: `Real.abs (perimeter (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 3.0), GeoGeom.xy (0.0, 3.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []}) - 10.0) < 1.0e~12` *)
  val perimeter : GeoGeom.t -> real

  (* `distance (a, b)` computes the minimum planar Euclidean distance between `a` and `b`.

     Returns `Real.posInf` when either geometry is empty.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `Real.abs (distance (GeoGeom.point (GeoGeom.xy (0.0, 0.0)), GeoGeom.point (GeoGeom.xy (3.0, 4.0))) - 5.0) < 1.0e~12` *)
  val distance : GeoGeom.t * GeoGeom.t -> real

  (* `nearestPoints (a, b)` returns a pair `(pa, pb)` of closest points on `a` and `b`, or `NONE` if empty.

     Raises: `GisError.GisError` with `InvalidCrs` on mismatched non-`NONE` SRIDs.

     Example: `case nearestPoints (GeoGeom.point (GeoGeom.xy (1.0, 3.0)), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (4.0, 0.0)])) of SOME (_, pb) => Real.abs (#x pb - 1.0) < 1.0e~12 andalso Real.abs (#y pb) < 1.0e~12 | NONE => false` *)
  val nearestPoints : GeoGeom.t * GeoGeom.t -> (GeoGeom.coord * GeoGeom.coord) option

  (* `hausdorffDistance (a, b)` computes the discrete planar Hausdorff distance between `a` and `b`.

     Raises: `GisError.GisError` with `InvalidCrs` on SRID mismatch or `InvalidGeometry` if empty.

     Example: `Real.abs (hausdorffDistance (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (4.0, 0.0)]), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 2.0), GeoGeom.xy (4.0, 2.0)])) - 2.0) < 1.0e~12` *)
  val hausdorffDistance : GeoGeom.t * GeoGeom.t -> real

  (* `hausdorffDistanceDensify (a, b, densifyFrac)` computes densified Hausdorff distance with fraction `densifyFrac` in `(0, 1]`.

     Raises: `GisError.GisError` with `InvalidCrs` or `InvalidGeometry` on invalid inputs. *)
  val hausdorffDistanceDensify : GeoGeom.t * GeoGeom.t * real -> real

  (* `frechetDistance (a, b)` computes the discrete Fr\'echet distance between vertex sequences of `a` and `b`.

     Raises: `GisError.GisError` with `InvalidCrs` on SRID mismatch or `InvalidGeometry` if empty.

     Example: `Real.abs (frechetDistance (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (3.0, 0.0)]), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 1.0), GeoGeom.xy (3.0, 1.0)])) - 1.0) < 1.0e~12` *)
  val frechetDistance : GeoGeom.t * GeoGeom.t -> real

  (* `centroid g` computes the dimension-weighted planar centroid of `g`, or `NONE` if empty.

     Example: `case centroid (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (4.0, 0.0), GeoGeom.xy (4.0, 2.0), GeoGeom.xy (0.0, 2.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []}) of SOME c => Real.abs (#x c - 2.0) < 1.0e~12 andalso Real.abs (#y c - 1.0) < 1.0e~12 | NONE => false` *)
  val centroid : GeoGeom.t -> GeoGeom.coord option

  (* `pointOnSurface g` returns a coordinate guaranteed to lie on or strictly inside `g`, or `NONE` if empty.

     Example: `case pointOnSurface (GeoGeom.point (GeoGeom.xy (5.0, 6.0))) of SOME c => Real.== (#x c, 5.0) | NONE => false` *)
  val pointOnSurface : GeoGeom.t -> GeoGeom.coord option

  (* `polylabel (tol, g)` finds the pole of inaccessibility of `g` within tolerance `tol`.

     Uses the Garcia-Castellanos / Mapbox grid-refinement algorithm; returns `NONE` on empty or non-polygonal inputs.

     Raises: `GisError.GisError` with `InvalidGeometry` if `tol <= 0.0` or non-finite.

     Example: `case polylabel (0.01, GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (4.0, 0.0), GeoGeom.xy (4.0, 4.0), GeoGeom.xy (0.0, 4.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []}) of SOME c => Real.abs (#x c - 2.0) < 0.02 andalso Real.abs (#y c - 2.0) < 0.02 | NONE => false` *)
  val polylabel : real * GeoGeom.t -> GeoGeom.coord option

  (* ---- Linear referencing ---- *)

  (* `lineInterpolatePoint (line, frac)` returns the point at normalized fraction `frac` along `line`.

     Clamps `frac` to `[0.0, 1.0]` and interpolates `z` and `m` when present.

     Raises: `GisError.GisError` with `InvalidGeometry` if `line` is not a line geometry.

     Example: `case #geom (lineInterpolatePoint (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (10.0, 0.0)]), 0.3)) of GeoGeom.Point (SOME c) => Real.abs (#x c - 3.0) < 1.0e~12 | _ => false` *)
  val lineInterpolatePoint : GeoGeom.t * real -> GeoGeom.t

  (* `lineLocatePoint (line, pt)` returns the normalized fraction in `[0.0, 1.0]` closest to `pt` on `line`.

     Raises: `GisError.GisError` with `InvalidCrs` on SRID mismatch or `InvalidGeometry` on non-line/non-point.

     Example: `Real.abs (lineLocatePoint (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (10.0, 0.0)]), GeoGeom.point (GeoGeom.xy (2.5, 5.0))) - 0.25) < 1.0e~12` *)
  val lineLocatePoint : GeoGeom.t * GeoGeom.t -> real

  (* `lineSubstring (line, startFrac, endFrac)` extracts the sub-line between fractions `[startFrac, endFrac]`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `line` is not a line geometry.

     Example: `Real.abs (length (lineSubstring (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (10.0, 0.0)]), 0.2, 0.7)) - 5.0) < 1.0e~12` *)
  val lineSubstring : GeoGeom.t * real * real -> GeoGeom.t

  (* ---- Hulls, triangulations, and bounding shapes ---- *)

  (* `convexHull g` returns the minimal convex geometry enclosing `g`.

     Example: `Real.abs (area (convexHull (GeoGeom.multiPoint (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 2.0), GeoGeom.xy (0.0, 2.0), GeoGeom.xy (1.0, 1.0)]))) - 4.0) < 1.0e~12` *)
  val convexHull : GeoGeom.t -> GeoGeom.t

  (* `concaveHull (ratio, g)` computes a concave hull polygon with edge-length ratio `ratio` in `[0.0, 1.0]`.

     Example: `not (GeoGeom.isEmpty (concaveHull (0.5, GeoGeom.multiPoint (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (4.0, 0.0), GeoGeom.xy (2.0, 1.0), GeoGeom.xy (4.0, 4.0), GeoGeom.xy (0.0, 4.0)]))))` *)
  val concaveHull : real * GeoGeom.t -> GeoGeom.t

  (* `delaunay g` computes the Delaunay triangulation of the vertices in `g`.

     Example: `GeoGeom.partCount (delaunay (GeoGeom.multiPoint (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 2.0), GeoGeom.xy (0.0, 2.0)]))) = 2` *)
  val delaunay : GeoGeom.t -> GeoGeom.t

  (* `voronoi (boundsOpt, g)` computes clipped Voronoi cells for the vertices of `g`.

     Example: `GeoGeom.partCount (voronoi (SOME {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0}, GeoGeom.multiPoint (Vector.fromList [GeoGeom.xy (2.0, 5.0), GeoGeom.xy (8.0, 5.0)]))) = 2` *)
  val voronoi : GeoGeom.bbox option * GeoGeom.t -> GeoGeom.t

  (* `minimumRotatedRectangle g` computes the minimum-area oriented bounding rectangle of `g`.

     Example: `Real.abs (area (minimumRotatedRectangle (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (3.0, 0.0), GeoGeom.xy (3.0, 2.0), GeoGeom.xy (0.0, 2.0)]))) - 6.0) < 1.0e~12` *)
  val minimumRotatedRectangle : GeoGeom.t -> GeoGeom.t

  (* `minimumBoundingCircle g` computes the minimum enclosing circle of `g` as a 64-gon polygon.

     Example: `GeoGeom.geomTypeName (minimumBoundingCircle (GeoGeom.multiPoint (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0)]))) = "Polygon"` *)
  val minimumBoundingCircle : GeoGeom.t -> GeoGeom.t

  (* `minimumBoundingRadius g` returns the exact minimum enclosing circle `{center, radius}`, or `NONE` if empty.

     Example: `case minimumBoundingRadius (GeoGeom.multiPoint (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0)])) of SOME r => Real.abs (#radius r - 1.0) < 1.0e~12 | NONE => false` *)
  val minimumBoundingRadius : GeoGeom.t -> {center : GeoGeom.coord, radius : real} option
end
