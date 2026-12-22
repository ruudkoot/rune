(* OGC GeoTIFF 1.1 (19-008r4) and Cloud-Optimized GeoTIFF (COG) codec,
   GeoKey/CRS mapper, O(1) spatial-bbox tile reader, and PROJ shift-grid
   loader for `lib/gis/raster`.

   Area: Geospatial and GIS

   See also: `GEO_RASTER`, `CRS`, `PROJ`, `TIFF_STREAM` *)
signature GEO_TIFF =
sig
  (* ---- Types ---- *)

  (* Pixel-to-space tiepoint alignment convention (`GTRasterTypeGeoKey = 1025`). *)
  datatype raster_type =
      PixelIsArea   (* Tiepoint `(0, 0)` corresponds to the upper-left corner of pixel `(0, 0)`. *)
    | PixelIsPoint  (* Tiepoint `(0, 0)` corresponds to the center of pixel `(0, 0)`. *)

  (* Typed payload value stored in a GeoTIFF GeoKey entry. *)
  datatype geokey_value =
      GkShort of int
    | GkDoubles of real list
    | GkAscii of string

  (* A single GeoTIFF 1.1 GeoKey entry pairing its numeric key ID with its typed value. *)
  type geokey = {
    keyId : int,
    value : geokey_value
  }

  (* Rational Polynomial Coefficients (RPC, tag `50844`) sensor model parameters. *)
  type rpc_model = {
    errBias : real,
    errRand : real,
    lineOffset : real,
    sampleOffset : real,
    latOffset : real,
    lonOffset : real,
    heightOffset : real,
    lineScale : real,
    sampleScale : real,
    latScale : real,
    lonScale : real,
    heightScale : real,
    lineNumCoeff : real vector,
    lineDenCoeff : real vector,
    sampleNumCoeff : real vector,
    sampleDenCoeff : real vector
  }

  (* Parsed GeoTIFF metadata summary exposed by streaming readers. *)
  type metadata = {
    width : int,
    height : int,
    bandCount : int,
    bandTypes : GeoRaster.band_type vector,
    geotransform : GeoRaster.geotransform,
    crs : Crs.t option,
    rasterType : raster_type,
    noData : real option,
    gdalMetadata : string option,
    rpc : rpc_model option,
    overviewCount : int
  }

  (* Structural Cloud-Optimized GeoTIFF (COG) compliance report from `validateCog`. *)
  type cog_report = {
    isValid : bool,
    pageCount : int,
    isTiled : bool,
    hasOverviews : bool,
    ifdsBeforeData : bool,
    issues : string list
  }

  (* Configurable options for `writeWith`, `writeCogWith`, and `writeCogToSink`. *)
  type write_options = {
    byteOrder : Tiff.byte_order,
    bigTiff : bool,
    compression : Tiff.compression,
    predictor : Tiff.predictor,
    tileWidth : int,
    tileHeight : int,
    rasterType : raster_type,
    overviewFactors : int list,
    gdalMetadata : string option,
    rpc : rpc_model option
  }

  (* O(1) random-access multi-IFD GeoTIFF/COG reader. *)
  type reader

  (* ---- Well-known TIFF/GeoTIFF tag IDs and defaults ---- *)

  (* GeoTIFF `ModelPixelScaleTag` (`33550`). *)
  val tagModelPixelScale : int

  (* GeoTIFF `ModelTiepointTag` (`33922`). *)
  val tagModelTiepoint : int

  (* GeoTIFF `ModelTransformationTag` (`34264`). *)
  val tagModelTransformation : int

  (* GeoTIFF `GeoKeyDirectoryTag` (`34735`). *)
  val tagGeoKeyDirectory : int

  (* GeoTIFF `GeoDoubleParamsTag` (`34736`). *)
  val tagGeoDoubleParams : int

  (* GeoTIFF `GeoAsciiParamsTag` (`34737`). *)
  val tagGeoAsciiParams : int

  (* GDAL `GDAL_METADATA` XML tag (`42112`). *)
  val tagGdalMetadata : int

  (* GDAL `GDAL_NODATA` ASCII sentinel tag (`42113`). *)
  val tagGdalNodata : int

  (* GeoTIFF `RPCCoefficientTag` (`50844`). *)
  val tagRpcCoefficient : int

  (* Default tiled COG write options (LittleEndian, Deflate, 256x256 tiles, overviews `[2, 4]`).

     Example: `#tileWidth defaultWriteOptions = 256 andalso #rasterType defaultWriteOptions = PixelIsArea` *)
  val defaultWriteOptions : write_options

  (* ---- GeoKey and CRS codecs ---- *)

  (* `decodeGeoKeys (order, tags)` extracts and validates GeoKey entries from raw TIFF tags.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded` if GeoKeyDirectory or param tags are malformed. *)
  val decodeGeoKeys : Tiff.byte_order * Tiff.raw_tag list -> geokey list

  (* `encodeGeoKeys (order, keys)` serializes GeoKeys into tags `34735`, `34736`, and `34737`. *)
  val encodeGeoKeys : Tiff.byte_order * geokey list -> Tiff.raw_tag list

  (* `crsToGeoKeys (crs, rtype)` translates a `Crs.t` and `raster_type` into OGC GeoTIFF 1.1 GeoKeys. *)
  val crsToGeoKeys : Crs.t * raster_type -> geokey list

  (* `geoKeysToCrs keys` resolves a `Crs.t` from GeoTIFF 1.1 GeoKeys when present.

     Raises: `GisError.GisError` with `InvalidCrs` if GeoKeys define an invalid CRS. *)
  val geoKeysToCrs : geokey list -> Crs.t option

  (* ---- Full GeoTIFF / COG readers and writers ---- *)

  (* `read bytes` decodes a GeoTIFF or COG byte vector into a `GeoRaster.t` using `GeoRaster.defaultLimits`.

     Raises: `GisError.GisError` on malformed TIFF/GeoTIFF data or limit violations.

     Example: `let val r = GeoRaster.constant {width = 8, height = 8, bandCount = 1, bandType = GeoRaster.F32, geotransform = GeoRaster.northUpGeotransform {originX = 500000.0, originY = 4000000.0, pixelWidth = 10.0, pixelHeightAbs = 10.0}, crs = SOME (Crs.fromEpsg 32631), noData = SOME ~9999.0, value = 123.5} val r2 = read (write r) in GeoRaster.width r2 = 8 andalso Real.abs (GeoRaster.getSample (r2, 0, 3, 4) - 123.5) < 1.0e~5 end` *)
  val read : Word8Vector.vector -> GeoRaster.t

  (* `readWithLimits lim bytes` decodes a GeoTIFF byte vector under explicit `lim`.

     Raises: `GisError.GisError` with `LimitExceeded` or `FormatError` on limit or parse failure. *)
  val readWithLimits : GeoRaster.limits -> Word8Vector.vector -> GeoRaster.t

  (* `readFile path` reads and decodes a GeoTIFF file using `GeoRaster.defaultLimits`.

     Raises: `GisError.GisError` or `IO.Io` on read or decode errors. *)
  val readFile : string -> GeoRaster.t

  (* `readFileWithLimits lim path` reads and decodes a GeoTIFF file under explicit `lim`. *)
  val readFileWithLimits : GeoRaster.limits -> string -> GeoRaster.t

  (* `readFromSource lim src` decodes a GeoTIFF from random-access `ByteSource.source` `src` under `lim`. *)
  val readFromSource : GeoRaster.limits -> ByteSource.source -> GeoRaster.t

  (* `write raster` encodes `raster` as a tiled GeoTIFF using `defaultWriteOptions`.

     Raises: `GisError.GisError` if encoding fails. *)
  val write : GeoRaster.t -> Word8Vector.vector

  (* `writeWith opts raster` encodes `raster` as a tiled GeoTIFF according to `opts`.

     Raises: `GisError.GisError` if options or bands are invalid. *)
  val writeWith : write_options -> GeoRaster.t -> Word8Vector.vector

  (* `writeFile (path, raster)` encodes `raster` as a tiled GeoTIFF and writes it to `path`. *)
  val writeFile : string * GeoRaster.t -> unit

  (* `writeCog raster` encodes `raster` as a Cloud-Optimized GeoTIFF with IFD-before-data pyramid layout.

     Example: `let val r = GeoRaster.constant {width = 32, height = 32, bandCount = 1, bandType = GeoRaster.U8, geotransform = GeoRaster.identityGeotransform, crs = SOME Crs.wgs84, noData = NONE, value = 7.0} val cog = writeCog r val rep = validateCog cog in #isValid rep andalso #ifdsBeforeData rep andalso #isTiled rep andalso #hasOverviews rep end` *)
  val writeCog : GeoRaster.t -> Word8Vector.vector

  (* `writeCogWith opts raster` encodes `raster` as a Cloud-Optimized GeoTIFF according to `opts`. *)
  val writeCogWith : write_options -> GeoRaster.t -> Word8Vector.vector

  (* `writeCogFile (path, raster)` writes a Cloud-Optimized GeoTIFF to `path`. *)
  val writeCogFile : string * GeoRaster.t -> unit

  (* `writeCogToSink opts sink raster` streams a Cloud-Optimized GeoTIFF to seekable `ByteSink.sink` `sink`.

     Raises: `GisError.GisError` if `sink` is not seekable or options are invalid. *)
  val writeCogToSink : write_options -> ByteSink.sink -> GeoRaster.t -> unit

  (* ---- COG validation ---- *)

  (* `validateCog bytes` inspects a GeoTIFF byte vector for COG compliance.

     Verifies tiled IFDs, IFD-before-tile-data byte ordering, and descending overview resolutions. *)
  val validateCog : Word8Vector.vector -> cog_report

  (* `validateCogSource src` inspects `src` in O(IFDs) I/O for COG compliance. *)
  val validateCogSource : ByteSource.source -> cog_report

  (* `validateCogFile path` inspects a GeoTIFF file in O(IFDs) I/O for COG compliance. *)
  val validateCogFile : string -> cog_report

  (* ---- O(1) Windowed spatial-bbox tile reader ---- *)

  (* `openReader path` opens a GeoTIFF/COG file lazily without decoding pixel payloads.

     Raises: `GisError.GisError` on malformed headers or limit violations. *)
  val openReader : string -> reader

  (* `openReaderWithLimits lim path` opens a GeoTIFF/COG file lazily under `lim`. *)
  val openReaderWithLimits : GeoRaster.limits -> string -> reader

  (* `openReaderFromSource lim src` opens a GeoTIFF/COG `ByteSource.source` lazily in O(IFDs) I/O. *)
  val openReaderFromSource : GeoRaster.limits -> ByteSource.source -> reader

  (* `readerMetadata r` returns the parsed geospatial metadata and overview count of `r`. *)
  val readerMetadata : reader -> metadata

  (* `closeReader r` releases the underlying `ByteSource.source` handle (idempotent). *)
  val closeReader : reader -> unit

  (* `readWindowBbox (r, bbox)` reads only the full-resolution tiles intersecting `bbox`.

     Raises: `GisError.GisError` if `bbox` does not overlap the raster extent or `r` is closed. *)
  val readWindowBbox : reader * GeoGeom.bbox -> GeoRaster.t

  (* `readWindowBboxAtResolution (r, bbox, targetRes)` selects the matching overview and decodes only intersecting tiles.

     When `targetRes` is `SOME {targetPixelWidth, targetPixelHeight}`, selects the coarsest overview at or finer than `targetRes`.

     Raises: `GisError.GisError` if `bbox` does not overlap the raster extent or `r` is closed. *)
  val readWindowBboxAtResolution :
    reader * GeoGeom.bbox * {targetPixelWidth : real, targetPixelHeight : real} option -> GeoRaster.t

  (* `readWindowPixels (r, pageIdx, rect)` reads pixel rectangle `rect` from IFD `pageIdx` via O(tiles in window) I/O.

     Raises: `GisError.GisError` if `pageIdx` or `rect` is out of range or `r` is closed. *)
  val readWindowPixels : reader * int * Image.rect -> GeoRaster.t

  (* ---- PROJ GeoTIFF shift-grid loader ---- *)

  (* `loadShiftGrid bytes` extracts east/north arcsecond shift bands from a GeoTIFF into `Proj.shift_grid`.

     Reads band 0 (eastward shift) and band 1 (northward shift) in arcseconds unless
     `GDAL_METADATA` specifies `latitude_offset`/`longitude_offset` ordering or degree units.

     Raises: `GisError.GisError` if the GeoTIFF has fewer than 2 bands or invalid dimensions. *)
  val loadShiftGrid : Word8Vector.vector -> Proj.shift_grid

  (* `loadShiftGridWithLimits lim bytes` loads a PROJ shift grid from a GeoTIFF under `lim`. *)
  val loadShiftGridWithLimits : GeoRaster.limits -> Word8Vector.vector -> Proj.shift_grid

  (* `loadShiftGridFromSource lim src` loads a PROJ shift grid from `src` under `lim`. *)
  val loadShiftGridFromSource : GeoRaster.limits -> ByteSource.source -> Proj.shift_grid

  (* `loadShiftGridFile path` loads a PROJ shift grid from a GeoTIFF file. *)
  val loadShiftGridFile : string -> Proj.shift_grid
end
