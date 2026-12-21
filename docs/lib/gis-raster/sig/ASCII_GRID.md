# signature ASCII_GRID

[Geospatial Raster](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **ASCII_GRID**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/gis/raster/ascii\_grid\_sig.sml](../../../../lib/gis/raster/ascii_grid_sig.sml) |

## Synopsis

```sml
signature ASCII_GRID
structure AsciiGrid :> ASCII_GRID
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AsciiGrid`](../str/AsciiGrid.md) | ESRI ASCII Grid (.asc), ESRI World files (.tfw/.pgw/.jgw/.wld), and NASA SRTM .hgt digital elevation tile readers and writers (docs/plans/lib/gis.md, M13). | [lib/gis/raster/ascii\_grid.sml](../../../../lib/gis/raster/ascii_grid.sml) |

ESRI ASCII Grid (.asc), ESRI World files (.tfw/.pgw/.jgw/.wld), and NASA
SRTM .hgt digital elevation tile readers and writers for `lib/gis/raster`.

## Contents

[Constants](#constants) &middot;
[ESRI ASCII Grid (.asc)](#esri-ascii-grid-asc) &middot;
[ESRI World files (.tfw / .pgw / .jgw / .wld)](#esri-world-files-tfw--pgw--jgw--wld) &middot;
[NASA SRTM .hgt elevation tiles](#nasa-srtm-hgt-elevation-tiles)

## Interface

<pre>
signature ASCII_GRID =
sig
  val <a href="#val-srtm1size">srtm1Size</a> : int
  val <a href="#val-srtm3size">srtm3Size</a> : int
  val <a href="#val-srtmvoidvalue">srtmVoidValue</a> : real
  val <a href="#val-readasc">readAsc</a> : string -&gt; GeoRaster.t
  val <a href="#val-readascwithlimits">readAscWithLimits</a> : GeoRaster.limits -&gt; string -&gt; GeoRaster.t
  val <a href="#val-readascfile">readAscFile</a> : string -&gt; GeoRaster.t
  val <a href="#val-readascfilewithlimits">readAscFileWithLimits</a> : GeoRaster.limits -&gt; string -&gt; GeoRaster.t
  val <a href="#val-writeasc">writeAsc</a> : GeoRaster.t -&gt; string
  val <a href="#val-writeascwith">writeAscWith</a> : {<a href="#fld-writeascwith.band">band</a> : int, <a href="#fld-writeascwith.usecenter">useCenter</a> : bool, <a href="#fld-writeascwith.precision">precision</a> : int} -&gt; GeoRaster.t -&gt; string
  val <a href="#val-writeascfile">writeAscFile</a> : string * GeoRaster.t -&gt; unit
  val <a href="#val-parseworldfile">parseWorldFile</a> : string -&gt; GeoRaster.geotransform
  val <a href="#val-formatworldfile">formatWorldFile</a> : GeoRaster.geotransform -&gt; string
  val <a href="#val-readworldfile">readWorldFile</a> : string -&gt; GeoRaster.geotransform
  val <a href="#val-writeworldfile">writeWorldFile</a> : string * GeoRaster.geotransform -&gt; unit
  val <a href="#val-worldfileextension">worldFileExtension</a> : string -&gt; string
  val <a href="#val-companionworldfile">companionWorldFile</a> : string -&gt; string
  val <a href="#val-parsehgttilename">parseHgtTileName</a> : string -&gt; {<a href="#fld-parsehgttilename.latdeg">latDeg</a> : int, <a href="#fld-parsehgttilename.londeg">lonDeg</a> : int} option
  val <a href="#val-readhgt">readHgt</a> : {
    <a href="#fld-readhgt.bytes">bytes</a> : Word8Vector.vector,
    <a href="#fld-readhgt.swlatdeg">swLatDeg</a> : real,
    <a href="#fld-readhgt.swlondeg">swLonDeg</a> : real
  } -&gt; GeoRaster.t
  val <a href="#val-readhgtwith">readHgtWith</a> : {
    <a href="#fld-readhgtwith.limits">limits</a> : GeoRaster.limits,
    <a href="#fld-readhgtwith.swlatdeg">swLatDeg</a> : real,
    <a href="#fld-readhgtwith.swlondeg">swLonDeg</a> : real,
    <a href="#fld-readhgtwith.size">size</a> : int option
  } -&gt; Word8Vector.vector -&gt; GeoRaster.t
  val <a href="#val-readhgtfromsource">readHgtFromSource</a> : {
    <a href="#fld-readhgtfromsource.limits">limits</a> : GeoRaster.limits,
    <a href="#fld-readhgtfromsource.swlatdeg">swLatDeg</a> : real,
    <a href="#fld-readhgtfromsource.swlondeg">swLonDeg</a> : real,
    <a href="#fld-readhgtfromsource.size">size</a> : int option
  } -&gt; ByteSource.source -&gt; GeoRaster.t
  val <a href="#val-readhgtfile">readHgtFile</a> : string -&gt; GeoRaster.t
  val <a href="#val-readhgtfileat">readHgtFileAt</a> : {
    <a href="#fld-readhgtfileat.path">path</a> : string,
    <a href="#fld-readhgtfileat.swlatdeg">swLatDeg</a> : real,
    <a href="#fld-readhgtfileat.swlondeg">swLonDeg</a> : real
  } -&gt; GeoRaster.t
  val <a href="#val-writehgt">writeHgt</a> : GeoRaster.t -&gt; Word8Vector.vector
  val <a href="#val-writehgtfile">writeHgtFile</a> : string * GeoRaster.t -&gt; unit
end
</pre>

## Constants

### <a name="val-srtm1size"></a>`srtm1Size`

```sml
val srtm1Size : int
```

Standard grid side length for 1-arcsecond NASA SRTM tiles (`3601`).

**Example** `srtm1Size = 3601`

### <a name="val-srtm3size"></a>`srtm3Size`

```sml
val srtm3Size : int
```

Standard grid side length for 3-arcsecond NASA SRTM tiles (`1201`).

**Example** `srtm3Size = 1201`

### <a name="val-srtmvoidvalue"></a>`srtmVoidValue`

```sml
val srtmVoidValue : real
```

Standard void elevation sentinel (`~32768.0`) in NASA SRTM `.hgt` files.

**Example** `Real.== (srtmVoidValue, ~32768.0)`

## ESRI ASCII Grid (.asc)

### <a name="val-readasc"></a>`readAsc`

```sml
val readAsc : string -> GeoRaster.t
```

`readAsc text` parses an ESRI ASCII Grid string using [`GeoRaster.defaultLimits`](../sig/GEO_RASTER.md#val-defaultlimits).

Supports both `CELLSIZE` and `DX`/`DY`, `XLLCORNER`/`XLLCENTER`, `YLLCORNER`/`YLLCENTER`, and `NODATA_VALUE`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded` on malformed or oversized input.

**Example** `let val asc = "NCOLS 2\nNROWS 2\nXLLCORNER 10.0\nYLLCORNER 20.0\nCELLSIZE 5.0\nNODATA_VALUE -9999\n1 2\n3 -9999\n" val r = readAsc asc in GeoRaster.width r = 2 andalso GeoRaster.height r = 2 andalso Real.== (GeoRaster.getSample (r, 0, 1, 0), 2.0) andalso GeoRaster.isNoData (r, 0, 1, 1) end`

### <a name="val-readascwithlimits"></a>`readAscWithLimits`

```sml
val readAscWithLimits : GeoRaster.limits -> string -> GeoRaster.t
```

`readAscWithLimits lim text` parses an ESRI ASCII Grid string under pre-allocation limits `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `LimitExceeded` or `FormatError` when limits or syntax fail.

### <a name="val-readascfile"></a>`readAscFile`

```sml
val readAscFile : string -> GeoRaster.t
```

`readAscFile path` reads and parses an ESRI ASCII Grid `.asc` file using [`GeoRaster.defaultLimits`](../sig/GEO_RASTER.md#val-defaultlimits).

### <a name="val-readascfilewithlimits"></a>`readAscFileWithLimits`

```sml
val readAscFileWithLimits : GeoRaster.limits -> string -> GeoRaster.t
```

`readAscFileWithLimits lim path` reads and parses an ESRI ASCII Grid `.asc` file under `lim`.

### <a name="val-writeasc"></a>`writeAsc`

```sml
val writeAsc : GeoRaster.t -> string
```

`writeAsc raster` formats band 0 of `raster` as an ESRI ASCII Grid string.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` if `raster` is rotated.

### <a name="val-writeascwith"></a>`writeAscWith`

```sml
val writeAscWith : {band : int, useCenter : bool, precision : int} -> GeoRaster.t -> string
```

`writeAscWith opts raster` formats `band` of `raster` as `.asc` with configurable center/corner and precision.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range or `raster` is rotated.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writeascwith.band"></a>`band` | `int` |  |
| <a name="fld-writeascwith.usecenter"></a>`useCenter` | `bool` |  |
| <a name="fld-writeascwith.precision"></a>`precision` | `int` |  |

### <a name="val-writeascfile"></a>`writeAscFile`

```sml
val writeAscFile : string * GeoRaster.t -> unit
```

`writeAscFile (path, raster)` writes band 0 of `raster` as an ESRI ASCII Grid file to `path`.

## ESRI World files (.tfw / .pgw / .jgw / .wld)

### <a name="val-parseworldfile"></a>`parseWorldFile`

```sml
val parseWorldFile : string -> GeoRaster.geotransform
```

`parseWorldFile text` parses a 6-line ESRI World file into a corner-origin [`GeoRaster.geotransform`](../sig/GEO_RASTER.md#val-geotransform).

Converts the upper-left pixel-center world coordinates `(C, F)` to upper-left pixel-corner `(originX, originY)`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` if fewer/more than 6 finite values are present.

**Example** `let val gt = parseWorldFile "10.0\n0.0\n0.0\n-10.0\n105.0\n195.0\n" in Real.== (#originX gt, 100.0) andalso Real.== (#originY gt, 200.0) end`

### <a name="val-formatworldfile"></a>`formatWorldFile`

```sml
val formatWorldFile : GeoRaster.geotransform -> string
```

`formatWorldFile gt` formats a [`GeoRaster.geotransform`](../sig/GEO_RASTER.md#val-geotransform) as a 6-line ESRI World file string.

Applies the exact half-pixel offset from upper-left pixel corner to upper-left pixel center.

**Example** `let val gt = GeoRaster.northUpGeotransform {originX = 100.0, originY = 200.0, pixelWidth = 10.0, pixelHeightAbs = 10.0} val gt2 = parseWorldFile (formatWorldFile gt) in Real.abs (#originX gt2 - 100.0) < 1.0e~12 andalso Real.abs (#originY gt2 - 200.0) < 1.0e~12 end`

### <a name="val-readworldfile"></a>`readWorldFile`

```sml
val readWorldFile : string -> GeoRaster.geotransform
```

`readWorldFile path` reads and parses an ESRI World file from `path`.

### <a name="val-writeworldfile"></a>`writeWorldFile`

```sml
val writeWorldFile : string * GeoRaster.geotransform -> unit
```

`writeWorldFile (path, gt)` writes `gt` as an ESRI World file to `path`.

### <a name="val-worldfileextension"></a>`worldFileExtension`

```sml
val worldFileExtension : string -> string
```

`worldFileExtension imagePath` returns the standard World file extension (`".tfw"`, `".pgw"`, `".jgw"`, or `".wld"`).

**Example** `worldFileExtension "scene.tif" = ".tfw" andalso worldFileExtension "map.png" = ".pgw"`

### <a name="val-companionworldfile"></a>`companionWorldFile`

```sml
val companionWorldFile : string -> string
```

`companionWorldFile imagePath` returns the sibling World file path corresponding to `imagePath`.

**Example** `companionWorldFile "/data/orthophoto.tif" = "/data/orthophoto.tfw"`

## NASA SRTM .hgt elevation tiles

### <a name="val-parsehgttilename"></a>`parseHgtTileName`

```sml
val parseHgtTileName : string -> {latDeg : int, lonDeg : int} option
```

`parseHgtTileName path` extracts `(latDeg, lonDeg)` from an SRTM filename like `"N37W122.hgt"`.

**Example** `parseHgtTileName "/srtm/N37W122.hgt" = SOME {latDeg = 37, lonDeg = ~122}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsehgttilename.latdeg"></a>`latDeg` | `int` |  |
| <a name="fld-parsehgttilename.londeg"></a>`lonDeg` | `int` |  |

### <a name="val-readhgt"></a>`readHgt`

```sml
val readHgt : {
  bytes : Word8Vector.vector,
  swLatDeg : real,
  swLonDeg : real
} -> GeoRaster.t
```

`readHgt spec` decodes a standard 1-arcsec (`3601x3601`) or 3-arcsec (`1201x1201`) `.hgt` buffer.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded` on unexpected size or limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readhgt.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-readhgt.swlatdeg"></a>`swLatDeg` | `real` |  |
| <a name="fld-readhgt.swlondeg"></a>`swLonDeg` | `real` |  |

### <a name="val-readhgtwith"></a>`readHgtWith`

```sml
val readHgtWith : {
  limits : GeoRaster.limits,
  swLatDeg : real,
  swLonDeg : real,
  size : int option
} -> Word8Vector.vector -> GeoRaster.t
```

`readHgtWith spec bytes` decodes a `.hgt` buffer with explicit limits and optional custom square [`size`](../../basis/sig/STRING.md#val-size).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded` if byte length or limits fail.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readhgtwith.limits"></a>`limits` | `GeoRaster.limits` |  |
| <a name="fld-readhgtwith.swlatdeg"></a>`swLatDeg` | `real` |  |
| <a name="fld-readhgtwith.swlondeg"></a>`swLonDeg` | `real` |  |
| <a name="fld-readhgtwith.size"></a>`size` | `int option` |  |

### <a name="val-readhgtfromsource"></a>`readHgtFromSource`

```sml
val readHgtFromSource : {
  limits : GeoRaster.limits,
  swLatDeg : real,
  swLonDeg : real,
  size : int option
} -> ByteSource.source -> GeoRaster.t
```

`readHgtFromSource spec src` decodes a `.hgt` tile from random-access [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) `src`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readhgtfromsource.limits"></a>`limits` | `GeoRaster.limits` |  |
| <a name="fld-readhgtfromsource.swlatdeg"></a>`swLatDeg` | `real` |  |
| <a name="fld-readhgtfromsource.swlondeg"></a>`swLonDeg` | `real` |  |
| <a name="fld-readhgtfromsource.size"></a>`size` | `int option` |  |

### <a name="val-readhgtfile"></a>`readHgtFile`

```sml
val readHgtFile : string -> GeoRaster.t
```

`readHgtFile path` reads an SRTM `.hgt` file, inferring SW corner coordinates from its filename.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if filename coordinates cannot be parsed or tile bytes are invalid.

### <a name="val-readhgtfileat"></a>`readHgtFileAt`

```sml
val readHgtFileAt : {
  path : string,
  swLatDeg : real,
  swLonDeg : real
} -> GeoRaster.t
```

`readHgtFileAt spec` reads an SRTM `.hgt` file at explicit SW corner coordinates `(swLatDeg, swLonDeg)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readhgtfileat.path"></a>`path` | `string` |  |
| <a name="fld-readhgtfileat.swlatdeg"></a>`swLatDeg` | `real` |  |
| <a name="fld-readhgtfileat.swlondeg"></a>`swLonDeg` | `real` |  |

### <a name="val-writehgt"></a>`writeHgt`

```sml
val writeHgt : GeoRaster.t -> Word8Vector.vector
```

`writeHgt raster` serializes band 0 of a square raster as big-endian [`Int16`](../../basis/str/Int16.md) SRTM `.hgt` bytes.

Maps `NoData` and non-finite samples to `~32768`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `raster` is not square or has fewer than 2 cells per side.

### <a name="val-writehgtfile"></a>`writeHgtFile`

```sml
val writeHgtFile : string * GeoRaster.t -> unit
```

`writeHgtFile (path, raster)` writes band 0 of `raster` as an SRTM `.hgt` file to `path`.

## See also

[`GEO_RASTER`](../sig/GEO_RASTER.md), [`GEO_TIFF`](../sig/GEO_TIFF.md)

---

<sub>Generated by runedoc from lib/gis/raster/ascii\_grid\_sig.sml; do not edit.</sub>
