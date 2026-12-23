(* Raster reprojection, resampling, cropping, mosaicking, and overview
   pyramid generation for `lib/gis/raster`.

   Area: Geospatial and GIS

   See also: `GEO_RASTER`, `GEO_TIFF`, `PROJ`, `CRS` *)
signature RASTER_WARP =
sig
  (* ---- Types ---- *)

  (* Pixel resampling and aggregation kernel. *)
  datatype resample =
      Nearest   (* Nearest-neighbor point sampling. *)
    | Bilinear  (* 2x2 bilinear interpolation. *)
    | Bicubic   (* 4x4 Catmull-Rom bicubic interpolation. *)
    | Lanczos3  (* 6x6 windowed sinc Lanczos (a = 3) interpolation. *)
    | Average   (* Mean of valid source samples in cell footprint. *)
    | Mode      (* Most frequent rounded value in cell footprint. *)
    | Min       (* Minimum valid source sample in cell footprint. *)
    | Max       (* Maximum valid source sample in cell footprint. *)

  (* Target grid geometry specification for `warpToGrid`. *)
  type target_grid = {
    width : int,
    height : int,
    geotransform : GeoRaster.geotransform,
    crs : Crs.t option
  }

  (* ---- Reprojection and grid warping ---- *)

  (* `warpToGrid spec` resamples `src` onto `dstGrid` using inverse CRS projection.

     Propagates NoData across out-of-bounds areas and respects `dstBandType` and `dstNoData`.

     Raises: `GisError.GisError` on invalid dimensions, projection failure, or limit violations.

     Example: `let val r = GeoRaster.constant {width = 4, height = 4, bandCount = 1, bandType = GeoRaster.F32, geotransform = GeoRaster.identityGeotransform, crs = SOME Crs.wgs84, noData = NONE, value = 5.0} val w = RasterWarp.warpToGrid {src = r, dstGrid = {width = 2, height = 2, geotransform = GeoRaster.identityGeotransform, crs = SOME Crs.wgs84}, resample = RasterWarp.Bilinear, dstBandType = NONE, dstNoData = NONE, gridProvider = NONE} in GeoRaster.width w = 2 andalso Real.abs (GeoRaster.getSample (w, 0, 0, 0) - 5.0) < 1.0e~6 end` *)
  val warpToGrid : {
    src : GeoRaster.t,
    dstGrid : target_grid,
    resample : resample,
    dstBandType : GeoRaster.band_type option,
    dstNoData : real option,
    gridProvider : Proj.grid_provider option
  } -> GeoRaster.t

  (* `warpToGridWithLimits lim spec` resamples `src` onto `dstGrid` under explicit `lim`.

     Raises: `GisError.GisError` with `LimitExceeded` or `ProjectionDomain` on failure. *)
  val warpToGridWithLimits : GeoRaster.limits -> {
    src : GeoRaster.t,
    dstGrid : target_grid,
    resample : resample,
    dstBandType : GeoRaster.band_type option,
    dstNoData : real option,
    gridProvider : Proj.grid_provider option
  } -> GeoRaster.t

  (* `warpToCrs spec` reprojects `src` into `dstCrs`, computing bounds and resolution automatically.

     When `targetRes` is `NONE`, estimates output pixel spacing from projected source bounds.

     Raises: `GisError.GisError` on missing source CRS, projection failure, or limit violations.

     Example: `let val gt = GeoRaster.northUpGeotransform {originX = 0.0, originY = 2.0, pixelWidth = 0.5, pixelHeightAbs = 0.5} val r = GeoRaster.constant {width = 4, height = 4, bandCount = 1, bandType = GeoRaster.F32, geotransform = gt, crs = SOME Crs.wgs84, noData = SOME ~9999.0, value = 10.0} val w = RasterWarp.warpToCrs {src = r, dstCrs = Crs.webMercator, targetRes = NONE, resample = RasterWarp.Nearest, dstBandType = NONE, gridProvider = NONE} in GeoRaster.width w > 0 andalso GeoRaster.height w > 0 end` *)
  val warpToCrs : {
    src : GeoRaster.t,
    dstCrs : Crs.t,
    targetRes : (real * real) option,
    resample : resample,
    dstBandType : GeoRaster.band_type option,
    gridProvider : Proj.grid_provider option
  } -> GeoRaster.t

  (* ---- Cropping, masking, mosaicking, and overviews ---- *)

  (* `crop {src, bbox}` clips `src` to the pixel window intersecting `bbox`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `bbox` is invalid or disjoint from `src`.

     Example: `let val gt = GeoRaster.northUpGeotransform {originX = 0.0, originY = 10.0, pixelWidth = 1.0, pixelHeightAbs = 1.0} val r = GeoRaster.constant {width = 10, height = 10, bandCount = 1, bandType = GeoRaster.U8, geotransform = gt, crs = NONE, noData = NONE, value = 3.0} val c = RasterWarp.crop {src = r, bbox = {minX = 2.0, minY = 3.0, maxX = 6.0, maxY = 8.0}} in GeoRaster.width c = 4 andalso GeoRaster.height c = 5 end` *)
  val crop : {
    src : GeoRaster.t,
    bbox : GeoGeom.bbox
  } -> GeoRaster.t

  (* `cropToGeom {src, geom, maskOutside}` clips `src` to `geom`'s envelope and optionally masks exterior pixels.

     Raises: `GisError.GisError` if `geom` is empty or disjoint from `src`. *)
  val cropToGeom : {
    src : GeoRaster.t,
    geom : GeoGeom.t,
    maskOutside : bool
  } -> GeoRaster.t

  (* `maskByGeom {src, geom, invert, noData}` masks pixels outside (or inside if `invert`) `geom` to NoData.

     Raises: `GisError.GisError` with `InvalidGeometry` if `geom` is empty. *)
  val maskByGeom : {
    src : GeoRaster.t,
    geom : GeoGeom.t,
    invert : bool,
    noData : real option
  } -> GeoRaster.t

  (* `mosaic {rasters, resample, crs}` composites multiple rasters onto a unified grid.

     Valid pixels from later rasters overwrite earlier ones; NoData gaps fall through.

     Raises: `GisError.GisError` if `rasters` is empty, band counts differ, or bounds exceed limits. *)
  val mosaic : {
    rasters : GeoRaster.t list,
    resample : resample,
    crs : Crs.t option
  } -> GeoRaster.t

  (* `buildOverviews {src, factors, resample}` generates reduced-resolution overview layers for `src`.

     Raises: `GisError.GisError` with `InvalidGeometry` if any factor is `< 2`.

     Example: `let val r = GeoRaster.constant {width = 8, height = 8, bandCount = 1, bandType = GeoRaster.U8, geotransform = GeoRaster.identityGeotransform, crs = NONE, noData = NONE, value = 9.0} val r2 = RasterWarp.buildOverviews {src = r, factors = [2, 4], resample = RasterWarp.Average} in List.length (GeoRaster.overviews r2) = 2 end` *)
  val buildOverviews : {
    src : GeoRaster.t,
    factors : int list,
    resample : resample
  } -> GeoRaster.t
end
