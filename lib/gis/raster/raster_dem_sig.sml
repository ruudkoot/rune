(* Digital Elevation Model (DEM) terrain derivatives, Marching Squares
   elevation contours and filled contour bands, line-of-sight viewshed, and
   D8 hydrological modeling for `lib/gis/raster`.

   Area: Geospatial and GIS

   See also: `GEO_RASTER`, `RASTER_OPS`, `GEO_GEOM` *)
signature RASTER_DEM =
sig
  (* ---- Types ---- *)

  (* Finite-difference gradient method for slope and aspect. *)
  datatype slope_method =
      Horn               (* 3x3 weighted Horn (1981) gradient operator. *)
    | ZevenbergenThorne  (* 4-neighbor Zevenbergen & Thorne (1987) gradient operator. *)

  (* Output angular or rise/run unit for `slope`. *)
  datatype slope_unit =
      Degrees  (* Slope angle in degrees `[0, 90)`. *)
    | Radians  (* Slope angle in radians `[0, pi/2)`. *)
    | Percent  (* Rise over run multiplied by `100.0`. *)

  (* A filled elevation contour band `[low, high]` and its polygon geometry. *)
  type contour_band = {
    low : real,
    high : real,
    geom : GeoGeom.t
  }

  (* ---- Terrain morphometry ---- *)

  (* `slope {dem, band, method, unit, zFactor}` computes terrain slope from elevation `band`.

     Raises: `GisError.GisError` if `band` is out of range or `zFactor <= 0.0`.

     Example: `let val gt = GeoRaster.northUpGeotransform {originX = 0.0, originY = 3.0, pixelWidth = 10.0, pixelHeightAbs = 10.0} val dem = GeoRaster.tabulate {width = 3, height = 3, bandCount = 1, bandType = GeoRaster.F32, geotransform = gt, crs = NONE, noData = NONE} (fn (_, x, _) => Real.fromInt x * 10.0) val s = RasterDem.slope {dem = dem, band = 0, method = RasterDem.Horn, unit = RasterDem.Degrees, zFactor = 1.0} in Real.abs (GeoRaster.getSample (s, 0, 1, 1) - 45.0) < 1.0e~4 end` *)
  val slope : {
    dem : GeoRaster.t,
    band : int,
    method : slope_method,
    unit : slope_unit,
    zFactor : real
  } -> GeoRaster.t

  (* `aspect {dem, band, method, zFactor}` computes steepest-descent azimuth in degrees `[0, 360)`.

     Returns `~1.0` for flat cells and preserves NoData cells.

     Raises: `GisError.GisError` if `band` is out of range or `zFactor <= 0.0`.

     Example: `let val gt = GeoRaster.northUpGeotransform {originX = 0.0, originY = 3.0, pixelWidth = 10.0, pixelHeightAbs = 10.0} val dem = GeoRaster.tabulate {width = 3, height = 3, bandCount = 1, bandType = GeoRaster.F32, geotransform = gt, crs = NONE, noData = NONE} (fn (_, x, _) => Real.fromInt (2 - x) * 10.0) val a = RasterDem.aspect {dem = dem, band = 0, method = RasterDem.Horn, zFactor = 1.0} in Real.abs (GeoRaster.getSample (a, 0, 1, 1) - 90.0) < 1.0e~4 end` *)
  val aspect : {
    dem : GeoRaster.t,
    band : int,
    method : slope_method,
    zFactor : real
  } -> GeoRaster.t

  (* `hillshade spec` computes single-light-source shaded relief in `[0.0, 255.0]`.

     Raises: `GisError.GisError` if `band` is out of range or `zFactor`/`scale` are non-positive. *)
  val hillshade : {
    dem : GeoRaster.t,
    band : int,
    azimuthDeg : real,
    altitudeDeg : real,
    zFactor : real,
    scale : real
  } -> GeoRaster.t

  (* `hillshadeMulti spec` computes multi-directional weighted hillshade in `[0.0, 255.0]`.

     Raises: `GisError.GisError` if `band` is out of range or `zFactor`/`scale` are non-positive. *)
  val hillshadeMulti : {
    dem : GeoRaster.t,
    band : int,
    altitudeDeg : real,
    zFactor : real,
    scale : real
  } -> GeoRaster.t

  (* `tri {dem, band}` computes Riley's Terrain Ruggedness Index over each 3x3 window.

     Raises: `GisError.GisError` if `band` is out of range. *)
  val tri : {
    dem : GeoRaster.t,
    band : int
  } -> GeoRaster.t

  (* `tpi {dem, band}` computes the Topographic Position Index (`center - mean(neighbors)`).

     Raises: `GisError.GisError` if `band` is out of range. *)
  val tpi : {
    dem : GeoRaster.t,
    band : int
  } -> GeoRaster.t

  (* `roughness {dem, band}` computes local elevation range `max(3x3) - min(3x3)`.

     Raises: `GisError.GisError` if `band` is out of range. *)
  val roughness : {
    dem : GeoRaster.t,
    band : int
  } -> GeoRaster.t

  (* ---- Elevation contours and viewshed ---- *)

  (* `contours {dem, band, interval, base}` extracts Marching Squares isolines at `base + k * interval`.

     Produces non-crossing chains closing cleanly on DEM boundaries or interior loops.

     Raises: `GisError.GisError` if `band` is out of range or `interval <= 0.0`. *)
  val contours : {
    dem : GeoRaster.t,
    band : int,
    interval : real,
    base : real
  } -> (real * GeoGeom.t) list

  (* `contourBands {dem, band, levels}` extracts filled polygon bands between consecutive thresholds.

     Raises: `GisError.GisError` if `band` is out of range or `levels` has fewer than 2 sorted thresholds. *)
  val contourBands : {
    dem : GeoRaster.t,
    band : int,
    levels : real vector
  } -> contour_band list

  (* `viewshed spec` computes a binary `U8` visibility mask (`1` visible, `0` hidden, `255` NoData).

     Accounts for observer/target heights, optional `maxRadius`, and Earth curvature/refraction.

     Raises: `GisError.GisError` if `band` is out of range or observer coordinates are outside `dem`. *)
  val viewshed : {
    dem : GeoRaster.t,
    band : int,
    observerX : real,
    observerY : real,
    observerHeight : real,
    targetHeight : real,
    maxRadius : real option,
    earthCurvature : bool,
    refractionCoeff : real
  } -> GeoRaster.t

  (* ---- D8 hydrological analysis ---- *)

  (* `fillSinks {dem, band}` fills topographic depressions via Barnes et al. (2014) Priority-Flood.

     Raises: `GisError.GisError` if `band` is out of range.

     Example: `let val dem = GeoRaster.tabulate {width = 3, height = 3, bandCount = 1, bandType = GeoRaster.F64, geotransform = GeoRaster.identityGeotransform, crs = NONE, noData = NONE} (fn (_, x, y) => if x = 1 andalso y = 1 then 1.0 else 5.0) val f = RasterDem.fillSinks {dem = dem, band = 0} in Real.>= (GeoRaster.getSample (f, 0, 1, 1), 5.0) end` *)
  val fillSinks : {
    dem : GeoRaster.t,
    band : int
  } -> GeoRaster.t

  (* `flowDirection {dem, band}` computes D8 flow directions (`1,2,4,8,16,32,64,128`, `0` pit/outlet, `255` NoData).

     Resolves flat plateaus toward their outlets to yield an acyclic drainage network.

     Raises: `GisError.GisError` if `band` is out of range. *)
  val flowDirection : {
    dem : GeoRaster.t,
    band : int
  } -> GeoRaster.t

  (* `flowAccumulation {flowDir}` computes contributing cell counts (including self, `>= 1.0`) via Kahn sort.

     Raises: `GisError.GisError` if `flowDir` contains invalid D8 direction codes or cycles. *)
  val flowAccumulation : {
    flowDir : GeoRaster.t
  } -> GeoRaster.t

  (* `extractStreams {flowAccum, flowDir, threshold}` extracts connected stream `LineString` reaches.

     Traces D8 paths for all cells with `flowAccum >= threshold`.

     Raises: `GisError.GisError` if raster dimensions differ or `threshold <= 0.0`. *)
  val extractStreams : {
    flowAccum : GeoRaster.t,
    flowDir : GeoRaster.t,
    threshold : real
  } -> GeoGeom.t

  (* `watersheds {flowDir, pourPoints}` delineates contributing `S32` basin IDs draining to `pourPoints`.

     Unassigned or NoData cells carry NoData `~1`.

     Raises: `GisError.GisError` on invalid `flowDir` codes. *)
  val watersheds : {
    flowDir : GeoRaster.t,
    pourPoints : (int * GeoGeom.coord) list
  } -> GeoRaster.t
end
