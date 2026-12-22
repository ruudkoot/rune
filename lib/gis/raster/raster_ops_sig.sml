(* Vector-to-raster and raster-to-vector bridges, zonal statistics, point and
   transect sampling, band math, focal filters, and NoData interpolation for
   `lib/gis/raster`.

   Area: Geospatial and GIS

   See also: `GEO_RASTER`, `GEO_GEOM`, `GEO_TOPO`, `GEO_VALID` *)
signature RASTER_OPS =
sig
  (* ---- Types ---- *)

  (* Descriptive statistics returned per zone by `zonalStats`. *)
  type zonal_stat = {
    count : int,
    sum : real,
    min : real,
    max : real,
    mean : real,
    stdDev : real,
    median : real,
    p25 : real,
    p75 : real
  }

  (* Single sample along a linear transect returned by `sampleProfile`. *)
  type profile_sample = {
    dist : real,
    coord : GeoGeom.coord,
    value : real option
  }

  (* ---- Vector <-> Raster bridges ---- *)

  (* `rasterize spec` burns vector `(geom, value)` pairs into a new `F64` raster grid.

     Supports Points, LineStrings, Polygons with holes, and Multi/Collection geometries.

     Raises: `GisError.GisError` on invalid dimensions, geotransform, or limit violations.

     Example: `let val gt = GeoRaster.northUpGeotransform {originX = 0.0, originY = 4.0, pixelWidth = 1.0, pixelHeightAbs = 1.0} val poly = GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (1.0, 1.0), GeoGeom.xy (3.0, 1.0), GeoGeom.xy (3.0, 3.0), GeoGeom.xy (1.0, 3.0), GeoGeom.xy (1.0, 1.0)], holes = Vector.fromList []} val r = RasterOps.rasterize {geoms = [(poly, 7.0)], width = 4, height = 4, geotransform = gt, crs = NONE, burnDefault = 0.0, noData = NONE, allTouched = false} in Real.== (GeoRaster.getSample (r, 0, 1, 1), 7.0) andalso Real.== (GeoRaster.getSample (r, 0, 0, 0), 0.0) end` *)
  val rasterize : {
    geoms : (GeoGeom.t * real) list,
    width : int,
    height : int,
    geotransform : GeoRaster.geotransform,
    crs : Crs.t option,
    burnDefault : real,
    noData : real option,
    allTouched : bool
  } -> GeoRaster.t

  (* `polygonize spec` extracts 4- or 8-connected equal-value regions into valid `GeoGeom.t` polygons.

     Preserves exact pixel-region topology, hole nesting, and total area.

     Raises: `GisError.GisError` if `band` is out of range or geotransform is singular.

     Example: `let val r = GeoRaster.constant {width = 2, height = 2, bandCount = 1, bandType = GeoRaster.U8, geotransform = GeoRaster.identityGeotransform, crs = NONE, noData = NONE, value = 4.0} val polys = RasterOps.polygonize {raster = r, band = 0, eightConnected = false, maskNoData = true} in List.length polys = 1 andalso Real.abs (GeoTopo.area (#2 (hd polys)) - 4.0) < 1.0e~9 end` *)
  val polygonize : {
    raster : GeoRaster.t,
    band : int,
    eightConnected : bool,
    maskNoData : bool
  } -> (real * GeoGeom.t) list

  (* ---- Zonal statistics and sampling ---- *)

  (* `zonalStats {raster, band, zones}` computes summary statistics over valid pixels inside each zone.

     Empty zones return `count = 0` and zeroed summary metrics; NoData cells are ignored.

     Raises: `GisError.GisError` if `band` is out of range.

     Example: `let val gt = GeoRaster.northUpGeotransform {originX = 0.0, originY = 2.0, pixelWidth = 1.0, pixelHeightAbs = 1.0} val r = GeoRaster.tabulate {width = 2, height = 2, bandCount = 1, bandType = GeoRaster.F32, geotransform = gt, crs = NONE, noData = NONE} (fn (_, x, y) => Real.fromInt (x + y * 2 + 1)) val z = GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 2.0), GeoGeom.xy (0.0, 2.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []} val res = RasterOps.zonalStats {raster = r, band = 0, zones = [(1, z)]} in case res of [(_, st)] => #count st = 4 andalso Real.abs (#mean st - 2.5) < 1.0e~6 | _ => false end` *)
  val zonalStats : {
    raster : GeoRaster.t,
    band : int,
    zones : (int * GeoGeom.t) list
  } -> (int * zonal_stat) list

  (* `samplePoints {raster, band, pts, bilinear}` samples `raster` at world coordinates `pts`.

     Returns `NONE` for out-of-bounds or NoData locations.

     Raises: `GisError.GisError` if `band` is out of range. *)
  val samplePoints : {
    raster : GeoRaster.t,
    band : int,
    pts : GeoGeom.coord vector,
    bilinear : bool
  } -> real option vector

  (* `sampleProfile {raster, band, line, stepDist, bilinear}` samples along `line` at `stepDist` intervals.

     Raises: `GisError.GisError` if `band` is out of range, `stepDist <= 0.0`, or `line` is not linear. *)
  val sampleProfile : {
    raster : GeoRaster.t,
    band : int,
    line : GeoGeom.t,
    stepDist : real,
    bilinear : bool
  } -> profile_sample vector

  (* ---- Map algebra, spectral indices, focal filters, and NoData filling ---- *)

  (* `mapBands spec` evaluates pointwise function `f` across aligned input raster bands.

     Propagates NoData when any input sample at a pixel is NoData or non-finite.

     Raises: `GisError.GisError` on mismatched dimensions, empty input, or invalid band indices.

     Example: `let val r = GeoRaster.constant {width = 2, height = 2, bandCount = 2, bandType = GeoRaster.F32, geotransform = GeoRaster.identityGeotransform, crs = NONE, noData = NONE, value = 3.0} val m = RasterOps.mapBands {rasters = [r, r], bandIndices = [0, 1], outBandType = GeoRaster.F32, noData = NONE, f = fn v => Vector.sub (v, 0) + Vector.sub (v, 1)} in Real.== (GeoRaster.getSample (m, 0, 0, 0), 6.0) end` *)
  val mapBands : {
    rasters : GeoRaster.t list,
    bandIndices : int list,
    outBandType : GeoRaster.band_type,
    noData : real option,
    f : real vector -> real
  } -> GeoRaster.t

  (* `ndvi {red, redBand, nir, nirBand}` computes `(nir - red) / (nir + red)` as an `F32` raster.

     Raises: `GisError.GisError` on mismatched dimensions or invalid band indices.

     Example: `let val red = GeoRaster.constant {width = 2, height = 2, bandCount = 1, bandType = GeoRaster.F32, geotransform = GeoRaster.identityGeotransform, crs = NONE, noData = NONE, value = 0.2} val nir = GeoRaster.constant {width = 2, height = 2, bandCount = 1, bandType = GeoRaster.F32, geotransform = GeoRaster.identityGeotransform, crs = NONE, noData = NONE, value = 0.6} val v = RasterOps.ndvi {red = red, redBand = 0, nir = nir, nirBand = 0} in Real.abs (GeoRaster.getSample (v, 0, 0, 0) - 0.5) < 1.0e~6 end` *)
  val ndvi : {
    red : GeoRaster.t,
    redBand : int,
    nir : GeoRaster.t,
    nirBand : int
  } -> GeoRaster.t

  (* `ndwi {green, greenBand, nir, nirBand}` computes `(green - nir) / (green + nir)` as an `F32` raster.

     Raises: `GisError.GisError` on mismatched dimensions or invalid band indices. *)
  val ndwi : {
    green : GeoRaster.t,
    greenBand : int,
    nir : GeoRaster.t,
    nirBand : int
  } -> GeoRaster.t

  (* `focalKernel {raster, band, kernel, normalize}` applies a 2D convolution kernel over `band`.

     Ignores NoData neighbors; when `normalize = true`, rescales by valid kernel weight sum.

     Raises: `GisError.GisError` if `band` is out of range or `kernel` is empty/non-rectangular. *)
  val focalKernel : {
    raster : GeoRaster.t,
    band : int,
    kernel : real vector vector,
    normalize : bool
  } -> GeoRaster.t

  (* `fillNoData {raster, band, maxSearchDist, smoothingPasses}` fills NoData holes by IDW interpolation.

     Searches valid neighbors within `maxSearchDist` pixels and runs `smoothingPasses` 3x3 passes.

     Raises: `GisError.GisError` if `band` is out of range or parameters are negative. *)
  val fillNoData : {
    raster : GeoRaster.t,
    band : int,
    maxSearchDist : real,
    smoothingPasses : int
  } -> GeoRaster.t
end
