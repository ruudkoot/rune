(* Ellipsoidal geodesy (Karney 2013 geodesics, rhumb lines, Haversine,
   Vincenty) and 3D reference-frame transforms (Geodetic, ECEF, ENU, NED) for
   `lib/gis`.

   Area: Geospatial and GIS

   See also: `GIS_ERROR`, `GEO_GEOM` *)
signature GEODESY =
sig
  (* ---- Reference ellipsoids ---- *)

  (* Reference ellipsoid defined by semi-major axis `a` in meters and inverse flattening `invF` (`0.0` for a sphere). *)
  type ellipsoid = {
    name : string,
    a : real,
    invF : real
  }

  (* WGS 84 reference ellipsoid (`a = 6378137.0` m, `invF = 298.257223563`). *)
  val wgs84 : ellipsoid

  (* GRS 1980 reference ellipsoid (`a = 6378137.0` m, `invF = 298.257222101`). *)
  val grs80 : ellipsoid

  (* Clarke 1866 reference ellipsoid (`a = 6378206.4` m, `invF = 294.9786982138982`). *)
  val clarke1866 : ellipsoid

  (* Bessel 1841 reference ellipsoid (`a = 6377397.155` m, `invF = 299.1528128`). *)
  val bessel1841 : ellipsoid

  (* Airy 1830 reference ellipsoid (`a = 6377563.396` m, `invF = 299.3249646`). *)
  val airy1830 : ellipsoid

  (* International 1924 (Hayford) reference ellipsoid (`a = 6378388.0` m, `invF = 297.0`). *)
  val intl1924 : ellipsoid

  (* Krassowsky 1940 reference ellipsoid (`a = 6378245.0` m, `invF = 298.3`). *)
  val krassowsky1940 : ellipsoid

  (* Everest 1830 (1937 Adjustment) reference ellipsoid (`a = 6377276.345` m, `invF = 300.8017`). *)
  val everest1830 : ellipsoid

  (* Mean Earth sphere (`a = 6371008.7714` m, `invF = 0.0`). *)
  val sphere : ellipsoid

  (* `customEllipsoid {name, a, invF}` validates and constructs a reference ellipsoid.

     Raises: `GisError.GisError` with `InvalidCrs` if `a` is non-positive or non-finite, or `invF` is not `0.0` or `>= 1.0`.

     Example: `Real.== (#a (Geodesy.customEllipsoid {name = "Unit", a = 1.0, invF = 0.0}), 1.0)` *)
  val customEllipsoid : {name : string, a : real, invF : real} -> ellipsoid

  (* `flattening ell` returns the flattening `f` (`0.0` when `invF = 0.0`, otherwise `1.0 / invF`).

     Example: `Real.== (Geodesy.flattening Geodesy.sphere, 0.0)` *)
  val flattening : ellipsoid -> real

  (* `semiMinor ell` returns the semi-minor axis `b = a * (1.0 - f)` in meters.

     Example: `Real.== (Geodesy.semiMinor Geodesy.sphere, #a Geodesy.sphere)` *)
  val semiMinor : ellipsoid -> real

  (* `eccentricitySq ell` returns the first eccentricity squared `e^2 = f * (2.0 - f)`.

     Example: `Real.== (Geodesy.eccentricitySq Geodesy.sphere, 0.0)` *)
  val eccentricitySq : ellipsoid -> real

  (* `secondEccentricitySq ell` returns the second eccentricity squared `e'^2 = e^2 / (1.0 - e^2)`.

     Example: `Real.== (Geodesy.secondEccentricitySq Geodesy.sphere, 0.0)` *)
  val secondEccentricitySq : ellipsoid -> real

  (* `authalicRadius ell` returns the radius in meters of a sphere with the same surface area as `ell`.

     Example: `Real.abs (Geodesy.authalicRadius Geodesy.sphere - #a Geodesy.sphere) < 1.0e~9` *)
  val authalicRadius : ellipsoid -> real

  (* ---- Karney (2013) ellipsoidal geodesics ---- *)

  (* `direct ell {latDeg, lonDeg, aziDeg, sMeters}` solves the direct geodesic problem via Karney (2013).

     Raises: `GisError.GisError` with `ProjectionDomain` on non-finite inputs or `|latDeg| > 90.0`.

     Example: `Real.abs (#latDeg (Geodesy.direct Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, aziDeg = 90.0, sMeters = 0.0})) < 1.0e~12` *)
  val direct : ellipsoid -> {
    latDeg : real,
    lonDeg : real,
    aziDeg : real,
    sMeters : real
  } -> {
    latDeg : real,
    lonDeg : real,
    azi2Deg : real,
    arcDeg : real,
    m12 : real,
    M12 : real,
    M21 : real,
    S12 : real
  }

  (* `inverse ell {lat1Deg, lon1Deg, lat2Deg, lon2Deg}` solves the inverse geodesic problem via Karney (2013).

     Raises: `GisError.GisError` with `ProjectionDomain` on non-finite inputs or latitudes outside `[-90.0, 90.0]`.

     Example: `Real.abs (#sMeters (Geodesy.inverse Geodesy.wgs84 {lat1Deg = 0.0, lon1Deg = 0.0, lat2Deg = 0.0, lon2Deg = 0.0})) < 1.0e~12` *)
  val inverse : ellipsoid -> {
    lat1Deg : real,
    lon1Deg : real,
    lat2Deg : real,
    lon2Deg : real
  } -> {
    sMeters : real,
    azi1Deg : real,
    azi2Deg : real,
    arcDeg : real,
    m12 : real,
    M12 : real,
    M21 : real,
    S12 : real
  }

  (* `geodesicLine ell {lat1Deg, lon1Deg, lat2Deg, lon2Deg, nSegments}` samples `nSegments + 1` geodesic waypoints as `(x = lonDeg, y = latDeg)`.

     Raises: `GisError.GisError` if `nSegments < 1`, coordinate limits are exceeded, or latitudes are out of range.

     Example: `Vector.length (Geodesy.geodesicLine Geodesy.wgs84 {lat1Deg = 0.0, lon1Deg = 0.0, lat2Deg = 10.0, lon2Deg = 10.0, nSegments = 4}) = 5` *)
  val geodesicLine : ellipsoid -> {
    lat1Deg : real,
    lon1Deg : real,
    lat2Deg : real,
    lon2Deg : real,
    nSegments : int
  } -> GeoGeom.coord vector

  (* `geodesicWaypoints ell {latDeg, lonDeg, aziDeg, sMeters, nSegments}` samples `nSegments + 1` waypoints along a forward geodesic.

     Raises: `GisError.GisError` if `nSegments < 1`, coordinate limits are exceeded, or inputs are outside the valid domain.

     Example: `Vector.length (Geodesy.geodesicWaypoints Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, aziDeg = 45.0, sMeters = 1000.0, nSegments = 5}) = 6` *)
  val geodesicWaypoints : ellipsoid -> {
    latDeg : real,
    lonDeg : real,
    aziDeg : real,
    sMeters : real,
    nSegments : int
  } -> GeoGeom.coord vector

  (* `polygonArea ell ring` computes signed geodesic area in `m^2` (positive CCW) and perimeter in `m` for `ring` (`x = lonDeg`, `y = latDeg`).

     Raises: `GisError.GisError` on non-finite coordinates or latitudes outside `[-90.0, 90.0]`.

     Example: `Real.abs (#perimeterMeters (Geodesy.polygonArea Geodesy.wgs84 (Vector.fromList []))) < 1.0e~12` *)
  val polygonArea : ellipsoid -> GeoGeom.coord vector -> {
    areaSqMeters : real,
    perimeterMeters : real
  }

  (* `geomPolygonArea ell g` computes non-negative geodesic area in `m^2` and perimeter in `m` across polygons with holes, multipolygons, and collections.

     Raises: `GisError.GisError` on non-finite coordinates or latitudes outside `[-90.0, 90.0]`.

     Example: `Real.== (#areaSqMeters (Geodesy.geomPolygonArea Geodesy.wgs84 (GeoGeom.empty GeoGeom.XY (GeoGeom.Polygon NONE))), 0.0)` *)
  val geomPolygonArea : ellipsoid -> GeoGeom.t -> {
    areaSqMeters : real,
    perimeterMeters : real
  }

  (* `geodesicLength ell g` computes total ellipsoidal geodesic length in meters across linear geometries or polygon boundaries in `g`.

     Raises: `GisError.GisError` on non-finite coordinates or latitudes outside `[-90.0, 90.0]`.

     Example: `Real.== (Geodesy.geodesicLength Geodesy.wgs84 (GeoGeom.empty GeoGeom.XY (GeoGeom.LineString (Vector.fromList []))), 0.0)` *)
  val geodesicLength : ellipsoid -> GeoGeom.t -> real

  (* ---- Rhumb lines and fast approximations ---- *)

  (* `rhumbDirect ell {latDeg, lonDeg, aziDeg, sMeters}` solves the direct ellipsoidal rhumb-line (loxodrome) problem.

     Raises: `GisError.GisError` with `ProjectionDomain` on invalid latitudes or paths extending past a pole.

     Example: `Real.abs (#latDeg (Geodesy.rhumbDirect Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, aziDeg = 90.0, sMeters = 0.0})) < 1.0e~12` *)
  val rhumbDirect : ellipsoid -> {
    latDeg : real,
    lonDeg : real,
    aziDeg : real,
    sMeters : real
  } -> {
    latDeg : real,
    lonDeg : real,
    S12 : real
  }

  (* `rhumbInverse ell {lat1Deg, lon1Deg, lat2Deg, lon2Deg}` solves the inverse ellipsoidal rhumb-line (loxodrome) problem.

     Raises: `GisError.GisError` with `ProjectionDomain` on non-finite inputs or latitudes outside `[-90.0, 90.0]`.

     Example: `Real.abs (#sMeters (Geodesy.rhumbInverse Geodesy.wgs84 {lat1Deg = 0.0, lon1Deg = 0.0, lat2Deg = 0.0, lon2Deg = 0.0})) < 1.0e~12` *)
  val rhumbInverse : ellipsoid -> {
    lat1Deg : real,
    lon1Deg : real,
    lat2Deg : real,
    lon2Deg : real
  } -> {
    sMeters : real,
    aziDeg : real,
    S12 : real
  }

  (* `haversine {lat1Deg, lon1Deg, lat2Deg, lon2Deg}` returns great-circle distance in meters on the mean Earth sphere (`6371008.7714` m).

     Raises: `GisError.GisError` with `ProjectionDomain` on non-finite inputs or latitudes outside `[-90.0, 90.0]`.

     Example: `Real.== (Geodesy.haversine {lat1Deg = 10.0, lon1Deg = 20.0, lat2Deg = 10.0, lon2Deg = 20.0}, 0.0)` *)
  val haversine : {
    lat1Deg : real,
    lon1Deg : real,
    lat2Deg : real,
    lon2Deg : real
  } -> real

  (* `vincentyDirect ell {latDeg, lonDeg, aziDeg, sMeters}` solves the direct ellipsoidal geodesic using Vincenty's iterative formula.

     Raises: `GisError.GisError` with `ProjectionDomain` on non-finite inputs or `|latDeg| > 90.0`.

     Example: `Real.abs (#latDeg (Geodesy.vincentyDirect Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, aziDeg = 0.0, sMeters = 0.0})) < 1.0e~12` *)
  val vincentyDirect : ellipsoid -> {
    latDeg : real,
    lonDeg : real,
    aziDeg : real,
    sMeters : real
  } -> {
    latDeg : real,
    lonDeg : real,
    azi2Deg : real
  }

  (* `vincentyInverse ell {lat1Deg, lon1Deg, lat2Deg, lon2Deg}` returns `SOME {sMeters, azi1Deg, azi2Deg}` or `NONE` if antipodal iteration fails to converge.

     Raises: `GisError.GisError` with `ProjectionDomain` on non-finite inputs or latitudes outside `[-90.0, 90.0]`.

     Example: `isSome (Geodesy.vincentyInverse Geodesy.wgs84 {lat1Deg = 0.0, lon1Deg = 0.0, lat2Deg = 0.0, lon2Deg = 1.0})` *)
  val vincentyInverse : ellipsoid -> {
    lat1Deg : real,
    lon1Deg : real,
    lat2Deg : real,
    lon2Deg : real
  } -> {
    sMeters : real,
    azi1Deg : real,
    azi2Deg : real
  } option

  (* ---- 3D reference frames ---- *)

  (* Earth-Centered, Earth-Fixed (ECEF) Cartesian coordinates in meters. *)
  type ecef = {
    x : real,
    y : real,
    z : real
  }

  (* Local tangent-plane East-North-Up (ENU) coordinates in meters. *)
  type enu = {
    east : real,
    north : real,
    up : real
  }

  (* Local tangent-plane North-East-Down (NED) coordinates in meters. *)
  type ned = {
    north : real,
    east : real,
    down : real
  }

  (* `geodeticToEcef ell {latDeg, lonDeg, altMeters}` converts geodetic coordinates on `ell` to ECEF `(x, y, z)` meters.

     Raises: `GisError.GisError` with `ProjectionDomain` on non-finite inputs or `|latDeg| > 90.0`.

     Example: `Real.abs (#x (Geodesy.geodeticToEcef Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, altMeters = 0.0}) - #a Geodesy.wgs84) < 1.0e~6` *)
  val geodeticToEcef : ellipsoid -> {
    latDeg : real,
    lonDeg : real,
    altMeters : real
  } -> ecef

  (* `ecefToGeodetic ell pt` converts ECEF `(x, y, z)` meters to geodetic `{latDeg, lonDeg, altMeters}` on `ell`.

     Raises: `GisError.GisError` with `ProjectionDomain` on non-finite coordinates.

     Example: `Real.abs (#altMeters (Geodesy.ecefToGeodetic Geodesy.wgs84 {x = #a Geodesy.wgs84, y = 0.0, z = 0.0})) < 1.0e~9` *)
  val ecefToGeodetic : ellipsoid -> ecef -> {
    latDeg : real,
    lonDeg : real,
    altMeters : real
  }

  (* `ecefToEnu ell origin pt` transforms ECEF `pt` into local ENU coordinates relative to geodetic `origin`.

     Raises: `GisError.GisError` with `ProjectionDomain` on non-finite inputs or `|latDeg| > 90.0`.

     Example: `Real.abs (#up (Geodesy.ecefToEnu Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, altMeters = 0.0} (Geodesy.geodeticToEcef Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, altMeters = 10.0})) - 10.0) < 1.0e~9` *)
  val ecefToEnu : ellipsoid -> {
    latDeg : real,
    lonDeg : real,
    altMeters : real
  } -> ecef -> enu

  (* `enuToEcef ell origin pt` transforms local ENU `pt` relative to geodetic `origin` into ECEF coordinates.

     Raises: `GisError.GisError` with `ProjectionDomain` on non-finite inputs or `|latDeg| > 90.0`.

     Example: `Real.abs (#x (Geodesy.enuToEcef Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, altMeters = 0.0} {east = 0.0, north = 0.0, up = 0.0}) - #a Geodesy.wgs84) < 1.0e~6` *)
  val enuToEcef : ellipsoid -> {
    latDeg : real,
    lonDeg : real,
    altMeters : real
  } -> enu -> ecef

  (* `ecefToNed ell origin pt` transforms ECEF `pt` into local NED coordinates relative to geodetic `origin`.

     Raises: `GisError.GisError` with `ProjectionDomain` on non-finite inputs or `|latDeg| > 90.0`.

     Example: `Real.abs (#down (Geodesy.ecefToNed Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, altMeters = 0.0} (Geodesy.geodeticToEcef Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, altMeters = 10.0})) + 10.0) < 1.0e~9` *)
  val ecefToNed : ellipsoid -> {
    latDeg : real,
    lonDeg : real,
    altMeters : real
  } -> ecef -> ned

  (* `nedToEcef ell origin pt` transforms local NED `pt` relative to geodetic `origin` into ECEF coordinates.

     Raises: `GisError.GisError` with `ProjectionDomain` on non-finite inputs or `|latDeg| > 90.0`.

     Example: `Real.abs (#x (Geodesy.nedToEcef Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, altMeters = 0.0} {north = 0.0, east = 0.0, down = 0.0}) - #a Geodesy.wgs84) < 1.0e~6` *)
  val nedToEcef : ellipsoid -> {
    latDeg : real,
    lonDeg : real,
    altMeters : real
  } -> ned -> ecef
end
