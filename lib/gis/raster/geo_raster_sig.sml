(* Multi-band georeferenced raster data model, affine geotransforms,
   NoData metadata, overview pyramids, and lossless `Image.t` bridges for
   `lib/gis/raster`.

   Area: Geospatial and GIS

   See also: `GEO_TIFF`, `ASCII_GRID`, `TIFF`, `IMAGE`, `CRS` *)
signature GEO_RASTER =
sig
  (* ---- Types ---- *)

  (* Sample storage element type across 8/16/32-bit integers and 32/64-bit floats. *)
  datatype band_type =
      U8   (* Unsigned 8-bit integer samples. *)
    | S8   (* Signed 8-bit integer samples. *)
    | U16  (* Unsigned 16-bit integer samples. *)
    | S16  (* Signed 16-bit integer samples. *)
    | U32  (* Unsigned 32-bit integer samples. *)
    | S32  (* Signed 32-bit integer samples. *)
    | F32  (* IEEE-754 32-bit floating-point samples. *)
    | F64  (* IEEE-754 64-bit floating-point samples. *)

  (* Typed single-band sample vector shared directly with `Tiff.band_data`. *)
  datatype band_data = datatype Tiff.band_data

  (* Six-parameter GDAL affine geotransform mapping pixel `(col, row)` to world `(x, y)`. *)
  type geotransform = {
    originX : real,      (* World X coordinate of upper-left corner of pixel `(0, 0)`. *)
    pixelWidth : real,   (* East-west pixel spacing (typically positive). *)
    rotX : real,         (* Row rotation term `dX / dRow`. *)
    originY : real,      (* World Y coordinate of upper-left corner of pixel `(0, 0)`. *)
    rotY : real,         (* Column rotation term `dY / dCol`. *)
    pixelHeight : real   (* North-south pixel spacing (typically negative for north-up rasters). *)
  }

  (* Per-band semantic metadata including NoData sentinel and linear calibration. *)
  type band_meta = {
    name : string option,
    noData : real option,
    scale : real,
    offset : real,
    unit : string option
  }

  (* Pre-allocation resource bounds enforced before raster buffer allocation. *)
  type limits = {
    maxWidth : int,
    maxHeight : int,
    maxPixels : int,
    maxBands : int,
    maxTotalSamples : int,
    maxInputBytes : int
  }

  (* Immutable multi-band georeferenced raster grid with optional CRS and overviews. *)
  type t

  (* ---- Limits and defaults ---- *)

  (* Default resource bounds (`65535x65535`, 16M pixels, 256 bands, 16M samples, 64 MiB input).

     Example: `#maxBands defaultLimits = 256 andalso #maxPixels defaultLimits > 0` *)
  val defaultLimits : limits

  (* Strict resource bounds suitable for untrusted inputs inside a 16 MiB VM heap.

     Example: `#maxPixels strictLimits < #maxPixels defaultLimits` *)
  val strictLimits : limits

  (* `fromTiffLimits lim` derives raster limits bounded by `Tiff.limits`. *)
  val fromTiffLimits : Tiff.limits -> limits

  (* `toTiffLimits lim` converts raster limits into `Tiff.limits`. *)
  val toTiffLimits : limits -> Tiff.limits

  (* `fromGisLimits lim` derives raster limits bounded by `GisLimits.limits`. *)
  val fromGisLimits : GisLimits.limits -> limits

  (* `checkDimensions (lim, w, h, bands)` validates positive dimensions and prevents overflow/OOM.

     Raises: `GisError.GisError` with `LimitExceeded` or `InvalidGeometry` when invalid. *)
  val checkDimensions : limits * int * int * int -> unit

  (* Default band metadata (`scale = 1.0`, `offset = 0.0`, `noData = NONE`).

     Example: `Real.== (#scale defaultBandMeta, 1.0) andalso Real.== (#offset defaultBandMeta, 0.0)` *)
  val defaultBandMeta : band_meta

  (* Identity north-up geotransform with origin `(0, 0)` and unit pixel size `(1, ~1)`. *)
  val identityGeotransform : geotransform

  (* `northUpGeotransform spec` constructs an unrotated north-up geotransform.

     Raises: `GisError.GisError` with `InvalidGeometry` if spacings are non-positive or non-finite.

     Example: `Real.== (#pixelHeight (northUpGeotransform {originX = 10.0, originY = 20.0, pixelWidth = 2.0, pixelHeightAbs = 5.0}), ~5.0)` *)
  val northUpGeotransform : {
    originX : real,
    originY : real,
    pixelWidth : real,
    pixelHeightAbs : real
  } -> geotransform

  (* ---- Constructors ---- *)

  (* `make spec` constructs and validates a multi-band raster using `defaultLimits`.

     Raises: `GisError.GisError` if dimensions, band lengths, geotransform, or limits are invalid. *)
  val make : {
    width : int,
    height : int,
    geotransform : geotransform,
    crs : Crs.t option,
    bands : band_data vector,
    meta : band_meta vector option,
    overviews : t list
  } -> t

  (* `makeWithLimits lim spec` constructs and validates a multi-band raster under `lim`.

     Raises: `GisError.GisError` with `LimitExceeded` or `InvalidGeometry` on invalid inputs. *)
  val makeWithLimits : limits -> {
    width : int,
    height : int,
    geotransform : geotransform,
    crs : Crs.t option,
    bands : band_data vector,
    meta : band_meta vector option,
    overviews : t list
  } -> t

  (* `tabulate spec f` builds a raster by evaluating `f (bandIdx, col, row)` under `defaultLimits`.

     Raises: `GisError.GisError` with `LimitExceeded` or `InvalidGeometry` on invalid dimensions.

     Example: `let val r = tabulate {width = 3, height = 2, bandCount = 1, bandType = F32, geotransform = identityGeotransform, crs = NONE, noData = NONE} (fn (_, x, y) => Real.fromInt (x + y * 10)) in Real.== (getSample (r, 0, 2, 1), 12.0) end` *)
  val tabulate : {
    width : int,
    height : int,
    bandCount : int,
    bandType : band_type,
    geotransform : geotransform,
    crs : Crs.t option,
    noData : real option
  } -> (int * int * int -> real) -> t

  (* `tabulateWithLimits lim spec f` builds a raster by evaluating `f (bandIdx, col, row)` under `lim`.

     Raises: `GisError.GisError` with `LimitExceeded` or `InvalidGeometry` on invalid dimensions. *)
  val tabulateWithLimits : limits -> {
    width : int,
    height : int,
    bandCount : int,
    bandType : band_type,
    geotransform : geotransform,
    crs : Crs.t option,
    noData : real option
  } -> (int * int * int -> real) -> t

  (* `constant spec` creates a uniform raster filled with `value`.

     Raises: `GisError.GisError` with `LimitExceeded` or `InvalidGeometry` on invalid dimensions.

     Example: `let val r = constant {width = 2, height = 2, bandCount = 1, bandType = U8, geotransform = identityGeotransform, crs = NONE, noData = NONE, value = 42.0} in Real.== (getSample (r, 0, 1, 1), 42.0) end` *)
  val constant : {
    width : int,
    height : int,
    bandCount : int,
    bandType : band_type,
    geotransform : geotransform,
    crs : Crs.t option,
    noData : real option,
    value : real
  } -> t

  (* `fromRawBands spec` wraps `Tiff.raw_bands` with geotransform, CRS, and optional NoData values.

     Raises: `GisError.GisError` on invalid dimensions, mismatched band lengths, or limit violations. *)
  val fromRawBands : {
    raw : Tiff.raw_bands,
    geotransform : geotransform,
    crs : Crs.t option,
    noData : real option vector option
  } -> t

  (* `toRawBands r` exports the bands of `r` as `Tiff.raw_bands`. *)
  val toRawBands : t -> Tiff.raw_bands

  (* ---- Queries and metadata ---- *)

  (* `width r` returns the number of columns in `r`.

     Example: `width (constant {width = 4, height = 3, bandCount = 1, bandType = U8, geotransform = identityGeotransform, crs = NONE, noData = NONE, value = 0.0}) = 4` *)
  val width : t -> int

  (* `height r` returns the number of rows in `r`. *)
  val height : t -> int

  (* `bandCount r` returns the number of bands in `r`. *)
  val bandCount : t -> int

  (* `bandType bd` returns the `band_type` tag of `bd`.

     Example: `bandType (BandF32 (Vector.fromList [1.0])) = F32` *)
  val bandType : band_data -> band_type

  (* `bandTypes r` returns the vector of `band_type` tags across all bands of `r`. *)
  val bandTypes : t -> band_type vector

  (* `bandLength bd` returns the number of samples in `bd`. *)
  val bandLength : band_data -> int

  (* `bandTypeName bt` returns a short canonical name (`"U8"`, `"F32"`, etc.) for `bt`.

     Example: `bandTypeName S16 = "S16"` *)
  val bandTypeName : band_type -> string

  (* `geotransform r` returns the 6-parameter affine geotransform of `r`. *)
  val geotransform : t -> geotransform

  (* `withGeotransform gt r` returns `r` with its geotransform replaced by `gt`. *)
  val withGeotransform : geotransform -> t -> t

  (* `crs r` returns the optional CRS attached to `r`. *)
  val crs : t -> Crs.t option

  (* `withCrs c r` returns `r` with its CRS replaced by `c`. *)
  val withCrs : Crs.t option -> t -> t

  (* `bands r` returns all sample band vectors of `r`. *)
  val bands : t -> band_data vector

  (* `band (r, idx)` returns band `idx` of `r`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `idx` is out of range. *)
  val band : t * int -> band_data

  (* `withBands bs r` returns `r` with its sample bands replaced by `bs`.

     Raises: `GisError.GisError` if band count or sample counts do not match `r`. *)
  val withBands : band_data vector -> t -> t

  (* `bandMeta (r, idx)` returns the `band_meta` of band `idx`.

     Raises: `GisError.GisError` if `idx` is out of range. *)
  val bandMeta : t * int -> band_meta

  (* `withBandMeta (idx, m) r` replaces the metadata of band `idx`.

     Raises: `GisError.GisError` if `idx` is out of range. *)
  val withBandMeta : int * band_meta -> t -> t

  (* `noData (r, idx)` returns the optional NoData sentinel of band `idx`.

     Raises: `GisError.GisError` if `idx` is out of range. *)
  val noData : t * int -> real option

  (* `withNoData (idx, nd) r` replaces the NoData sentinel of band `idx`.

     Raises: `GisError.GisError` if `idx` is out of range. *)
  val withNoData : int * real option -> t -> t

  (* `overviews r` returns the list of overview rasters attached to `r`. *)
  val overviews : t -> t list

  (* `withOverviews ovs r` attaches overview list `ovs` to `r`. *)
  val withOverviews : t list -> t -> t

  (* `buildOverviews (r, factors)` generates 2x2-averaged overview rasters for positive integer factors `>= 2`.

     Ignores NoData cells when averaging and falls back to NoData if an entire block is NoData.

     Raises: `GisError.GisError` if any factor is `< 2`. *)
  val buildOverviews : t * int list -> t

  (* ---- Pixel access and updates ---- *)

  (* `getSample (r, bandIdx, col, row)` reads the sample at `(col, row)` in `bandIdx` as `real`.

     Raises: `GisError.GisError` if `bandIdx`, `col`, or `row` is out of range. *)
  val getSample : t * int * int * int -> real

  (* `getScaled (r, bandIdx, col, row)` returns `NONE` at NoData cells or `SOME (sample * scale + offset)`.

     Raises: `GisError.GisError` if `bandIdx`, `col`, or `row` is out of range. *)
  val getScaled : t * int * int * int -> real option

  (* `isNoDataValue (ndOpt, v)` tests whether sample `v` matches `ndOpt` (handling `NaN`).

     Example: `isNoDataValue (SOME ~9999.0, ~9999.0) andalso not (isNoDataValue (SOME ~9999.0, 1.0))` *)
  val isNoDataValue : real option * real -> bool

  (* `isNoData (r, bandIdx, col, row)` returns `true` iff pixel `(col, row)` in `bandIdx` is NoData.

     Raises: `GisError.GisError` if `bandIdx`, `col`, or `row` is out of range. *)
  val isNoData : t * int * int * int -> bool

  (* `setSample (r, bandIdx, col, row, v)` returns a raster with sample `(col, row)` of `bandIdx` set to `v`.

     Raises: `GisError.GisError` if indices are out of range. *)
  val setSample : t * int * int * int * real -> t

  (* `mapBand (bandIdx, f) r` transforms every pixel `(col, row, v)` of `bandIdx` via `f`.

     Raises: `GisError.GisError` if `bandIdx` is out of range. *)
  val mapBand : int * (int * int * real -> real) -> t -> t

  (* `getBandReals (r, bandIdx)` extracts all samples of `bandIdx` as a row-major `real vector`.

     Raises: `GisError.GisError` if `bandIdx` is out of range. *)
  val getBandReals : t * int -> real vector

  (* ---- Coordinate transforms and spatial extent ---- *)

  (* `pixelToWorld gt (col, row)` transforms continuous pixel coordinates `(col, row)` to world `(x, y)`.

     Pixel `(0.0, 0.0)` is the upper-left corner of pixel `(0, 0)`, and `(0.5, 0.5)` is its center.

     Example: `let val gt = northUpGeotransform {originX = 100.0, originY = 200.0, pixelWidth = 10.0, pixelHeightAbs = 10.0} val (wx, wy) = pixelToWorld gt (2.0, 3.0) in Real.== (wx, 120.0) andalso Real.== (wy, 170.0) end` *)
  val pixelToWorld : geotransform -> real * real -> real * real

  (* `pixelCenterToWorld gt (col, row)` transforms integer pixel index `(col, row)` via center `(col + 0.5, row + 0.5)`.

     Example: `let val gt = northUpGeotransform {originX = 100.0, originY = 200.0, pixelWidth = 10.0, pixelHeightAbs = 10.0} val (wx, wy) = pixelCenterToWorld gt (0, 0) in Real.== (wx, 105.0) andalso Real.== (wy, 195.0) end` *)
  val pixelCenterToWorld : geotransform -> int * int -> real * real

  (* `worldToPixel gt (x, y)` applies the inverse affine transform to map world `(x, y)` to `(col, row)`.

     Raises: `GisError.GisError` with `TopologyError` if the affine matrix is singular or non-finite.

     Example: `let val gt = northUpGeotransform {originX = 100.0, originY = 200.0, pixelWidth = 10.0, pixelHeightAbs = 10.0} val (c, r) = worldToPixel gt (125.0, 165.0) in Real.abs (c - 2.5) < 1.0e~12 andalso Real.abs (r - 3.5) < 1.0e~12 end` *)
  val worldToPixel : geotransform -> real * real -> real * real

  (* `bounds r` returns the tight world-coordinate bounding box covering all four raster corners.

     Example: `let val r = constant {width = 4, height = 3, bandCount = 1, bandType = U8, geotransform = northUpGeotransform {originX = 10.0, originY = 30.0, pixelWidth = 2.0, pixelHeightAbs = 5.0}, crs = NONE, noData = NONE, value = 1.0} val b = bounds r in Real.== (#minX b, 10.0) andalso Real.== (#maxX b, 18.0) andalso Real.== (#minY b, 15.0) andalso Real.== (#maxY b, 30.0) end` *)
  val bounds : t -> GeoGeom.bbox

  (* ---- Lossless `Image.t` bridges ---- *)

  (* `toImage r` converts a 1..4-band raster `r` into an `Image.t`.

     Maps `U8` to `Gray8`/`GrayAlpha8`/`Rgb8`/`Rgba8`, `U16` to `Gray16`..`Rgba16`,
     `S8`/`S16`/`F32` to `Float32x4`, and `U32`/`S32`/`F64` to `Float64x4`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `bandCount r > 4`.

     Example: `let val r = constant {width = 2, height = 2, bandCount = 3, bandType = U8, geotransform = identityGeotransform, crs = NONE, noData = NONE, value = 200.0} val img = toImage r in Image.width img = 2 andalso #1 (Image.getRgba8 (img, 0, 0)) = 0w200 end` *)
  val toImage : t -> Image.t

  (* `fromImage spec` wraps an `Image.t` into a georeferenced `GeoRaster.t`.

     Preserves exact pixel values for 8-bit, 16-bit, `Float32x4`, and `Float64x4` images. *)
  val fromImage : {
    image : Image.t,
    geotransform : geotransform,
    crs : Crs.t option,
    noData : real option
  } -> t
end
