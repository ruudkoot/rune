(* ESRI ASCII Grid (.asc), ESRI World files (.tfw/.pgw/.jgw/.wld), and NASA
   SRTM .hgt digital elevation tile readers and writers for `lib/gis/raster`.

   Area: Geospatial and GIS

   See also: `GEO_RASTER`, `GEO_TIFF` *)
signature ASCII_GRID =
sig
  (* ---- Constants ---- *)

  (* Standard grid side length for 1-arcsecond NASA SRTM tiles (`3601`).

     Example: `srtm1Size = 3601` *)
  val srtm1Size : int

  (* Standard grid side length for 3-arcsecond NASA SRTM tiles (`1201`).

     Example: `srtm3Size = 1201` *)
  val srtm3Size : int

  (* Standard void elevation sentinel (`~32768.0`) in NASA SRTM `.hgt` files.

     Example: `Real.== (srtmVoidValue, ~32768.0)` *)
  val srtmVoidValue : real

  (* ---- ESRI ASCII Grid (.asc) ---- *)

  (* `readAsc text` parses an ESRI ASCII Grid string using `GeoRaster.defaultLimits`.

     Supports both `CELLSIZE` and `DX`/`DY`, `XLLCORNER`/`XLLCENTER`, `YLLCORNER`/`YLLCENTER`, and `NODATA_VALUE`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded` on malformed or oversized input.

     Example: `let val asc = "NCOLS 2\nNROWS 2\nXLLCORNER 10.0\nYLLCORNER 20.0\nCELLSIZE 5.0\nNODATA_VALUE -9999\n1 2\n3 -9999\n" val r = readAsc asc in GeoRaster.width r = 2 andalso GeoRaster.height r = 2 andalso Real.== (GeoRaster.getSample (r, 0, 1, 0), 2.0) andalso GeoRaster.isNoData (r, 0, 1, 1) end` *)
  val readAsc : string -> GeoRaster.t

  (* `readAscWithLimits lim text` parses an ESRI ASCII Grid string under pre-allocation limits `lim`.

     Raises: `GisError.GisError` with `LimitExceeded` or `FormatError` when limits or syntax fail. *)
  val readAscWithLimits : GeoRaster.limits -> string -> GeoRaster.t

  (* `readAscFile path` reads and parses an ESRI ASCII Grid `.asc` file using `GeoRaster.defaultLimits`. *)
  val readAscFile : string -> GeoRaster.t

  (* `readAscFileWithLimits lim path` reads and parses an ESRI ASCII Grid `.asc` file under `lim`. *)
  val readAscFileWithLimits : GeoRaster.limits -> string -> GeoRaster.t

  (* `writeAsc raster` formats band 0 of `raster` as an ESRI ASCII Grid string.

     Raises: `GisError.GisError` with `FormatError` if `raster` is rotated. *)
  val writeAsc : GeoRaster.t -> string

  (* `writeAscWith opts raster` formats `band` of `raster` as `.asc` with configurable center/corner and precision.

     Raises: `GisError.GisError` if `band` is out of range or `raster` is rotated. *)
  val writeAscWith : {band : int, useCenter : bool, precision : int} -> GeoRaster.t -> string

  (* `writeAscFile (path, raster)` writes band 0 of `raster` as an ESRI ASCII Grid file to `path`. *)
  val writeAscFile : string * GeoRaster.t -> unit

  (* ---- ESRI World files (.tfw / .pgw / .jgw / .wld) ---- *)

  (* `parseWorldFile text` parses a 6-line ESRI World file into a corner-origin `GeoRaster.geotransform`.

     Converts the upper-left pixel-center world coordinates `(C, F)` to upper-left pixel-corner `(originX, originY)`.

     Raises: `GisError.GisError` with `FormatError` if fewer/more than 6 finite values are present.

     Example: `let val gt = parseWorldFile "10.0\n0.0\n0.0\n-10.0\n105.0\n195.0\n" in Real.== (#originX gt, 100.0) andalso Real.== (#originY gt, 200.0) end` *)
  val parseWorldFile : string -> GeoRaster.geotransform

  (* `formatWorldFile gt` formats a `GeoRaster.geotransform` as a 6-line ESRI World file string.

     Applies the exact half-pixel offset from upper-left pixel corner to upper-left pixel center.

     Example: `let val gt = GeoRaster.northUpGeotransform {originX = 100.0, originY = 200.0, pixelWidth = 10.0, pixelHeightAbs = 10.0} val gt2 = parseWorldFile (formatWorldFile gt) in Real.abs (#originX gt2 - 100.0) < 1.0e~12 andalso Real.abs (#originY gt2 - 200.0) < 1.0e~12 end` *)
  val formatWorldFile : GeoRaster.geotransform -> string

  (* `readWorldFile path` reads and parses an ESRI World file from `path`. *)
  val readWorldFile : string -> GeoRaster.geotransform

  (* `writeWorldFile (path, gt)` writes `gt` as an ESRI World file to `path`. *)
  val writeWorldFile : string * GeoRaster.geotransform -> unit

  (* `worldFileExtension imagePath` returns the standard World file extension (`".tfw"`, `".pgw"`, `".jgw"`, or `".wld"`).

     Example: `worldFileExtension "scene.tif" = ".tfw" andalso worldFileExtension "map.png" = ".pgw"` *)
  val worldFileExtension : string -> string

  (* `companionWorldFile imagePath` returns the sibling World file path corresponding to `imagePath`.

     Example: `companionWorldFile "/data/orthophoto.tif" = "/data/orthophoto.tfw"` *)
  val companionWorldFile : string -> string

  (* ---- NASA SRTM .hgt elevation tiles ---- *)

  (* `parseHgtTileName path` extracts `(latDeg, lonDeg)` from an SRTM filename like `"N37W122.hgt"`.

     Example: `parseHgtTileName "/srtm/N37W122.hgt" = SOME {latDeg = 37, lonDeg = ~122}` *)
  val parseHgtTileName : string -> {latDeg : int, lonDeg : int} option

  (* `readHgt spec` decodes a standard 1-arcsec (`3601x3601`) or 3-arcsec (`1201x1201`) `.hgt` buffer.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded` on unexpected size or limits. *)
  val readHgt : {
    bytes : Word8Vector.vector,
    swLatDeg : real,
    swLonDeg : real
  } -> GeoRaster.t

  (* `readHgtWith spec bytes` decodes a `.hgt` buffer with explicit limits and optional custom square `size`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded` if byte length or limits fail. *)
  val readHgtWith : {
    limits : GeoRaster.limits,
    swLatDeg : real,
    swLonDeg : real,
    size : int option
  } -> Word8Vector.vector -> GeoRaster.t

  (* `readHgtFromSource spec src` decodes a `.hgt` tile from random-access `ByteSource.source` `src`. *)
  val readHgtFromSource : {
    limits : GeoRaster.limits,
    swLatDeg : real,
    swLonDeg : real,
    size : int option
  } -> ByteSource.source -> GeoRaster.t

  (* `readHgtFile path` reads an SRTM `.hgt` file, inferring SW corner coordinates from its filename.

     Raises: `GisError.GisError` if filename coordinates cannot be parsed or tile bytes are invalid. *)
  val readHgtFile : string -> GeoRaster.t

  (* `readHgtFileAt spec` reads an SRTM `.hgt` file at explicit SW corner coordinates `(swLatDeg, swLonDeg)`. *)
  val readHgtFileAt : {
    path : string,
    swLatDeg : real,
    swLonDeg : real
  } -> GeoRaster.t

  (* `writeHgt raster` serializes band 0 of a square raster as big-endian `Int16` SRTM `.hgt` bytes.

     Maps `NoData` and non-finite samples to `~32768`.

     Raises: `GisError.GisError` if `raster` is not square or has fewer than 2 cells per side. *)
  val writeHgt : GeoRaster.t -> Word8Vector.vector

  (* `writeHgtFile (path, raster)` writes band 0 of `raster` as an SRTM `.hgt` file to `path`. *)
  val writeHgtFile : string * GeoRaster.t -> unit
end
