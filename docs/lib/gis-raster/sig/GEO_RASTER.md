# signature GEO_RASTER

[Geospatial Raster](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_RASTER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 56 of 56 entries documented |
| Tests | not listed |
| Source | [lib/gis/raster/geo\_raster\_sig.sml](../../../../lib/gis/raster/geo_raster_sig.sml) |

## Synopsis

```sml
signature GEO_RASTER
structure GeoRaster :> GEO_RASTER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoRaster`](../str/GeoRaster.md) | Multi-band georeferenced raster data model, affine geotransforms, NoData metadata, overview pyramids, and lossless Image.t bridges (docs/plans/lib/gis.md, M13). | [lib/gis/raster/geo\_raster.sml](../../../../lib/gis/raster/geo_raster.sml) |

Multi-band georeferenced raster data model, affine geotransforms,
NoData metadata, overview pyramids, and lossless [`Image.t`](../../image/sig/IMAGE.md#type-t) bridges for
`lib/gis/raster`.

## Contents

[Types](#types) &middot;
[Limits and defaults](#limits-and-defaults) &middot;
[Constructors](#constructors) &middot;
[Queries and metadata](#queries-and-metadata) &middot;
[Pixel access and updates](#pixel-access-and-updates) &middot;
[Coordinate transforms and spatial extent](#coordinate-transforms-and-spatial-extent) &middot;
[Lossless \`Image.t\` bridges](#lossless-imaget-bridges)

## Interface

<pre>
signature GEO_RASTER =
sig
  datatype <a href="#type-band_type">band_type</a> =
      <a href="#con-u8">U8</a>
    | <a href="#con-s8">S8</a>
    | <a href="#con-u16">U16</a>
    | <a href="#con-s16">S16</a>
    | <a href="#con-u32">U32</a>
    | <a href="#con-s32">S32</a>
    | <a href="#con-f32">F32</a>
    | <a href="#con-f64">F64</a>
  datatype <a href="#type-band_data">band_data</a> = datatype Tiff.band_data
  type <a href="#type-geotransform">geotransform</a> = {
    <a href="#fld-geotransform.originx">originX</a> : real,
    <a href="#fld-geotransform.pixelwidth">pixelWidth</a> : real,
    <a href="#fld-geotransform.rotx">rotX</a> : real,
    <a href="#fld-geotransform.originy">originY</a> : real,
    <a href="#fld-geotransform.roty">rotY</a> : real,
    <a href="#fld-geotransform.pixelheight">pixelHeight</a> : real
  }
  type <a href="#type-band_meta">band_meta</a> = {
    <a href="#fld-band_meta.name">name</a> : string option,
    <a href="#fld-band_meta.nodata">noData</a> : real option,
    <a href="#fld-band_meta.scale">scale</a> : real,
    <a href="#fld-band_meta.offset">offset</a> : real,
    <a href="#fld-band_meta.unit">unit</a> : string option
  }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxwidth">maxWidth</a> : int,
    <a href="#fld-limits.maxheight">maxHeight</a> : int,
    <a href="#fld-limits.maxpixels">maxPixels</a> : int,
    <a href="#fld-limits.maxbands">maxBands</a> : int,
    <a href="#fld-limits.maxtotalsamples">maxTotalSamples</a> : int,
    <a href="#fld-limits.maxinputbytes">maxInputBytes</a> : int
  }
  type <a href="#type-t">t</a>
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-strictlimits">strictLimits</a> : limits
  val <a href="#val-fromtifflimits">fromTiffLimits</a> : Tiff.limits -&gt; limits
  val <a href="#val-totifflimits">toTiffLimits</a> : limits -&gt; Tiff.limits
  val <a href="#val-fromgislimits">fromGisLimits</a> : GisLimits.limits -&gt; limits
  val <a href="#val-checkdimensions">checkDimensions</a> : limits * int * int * int -&gt; unit
  val <a href="#val-defaultbandmeta">defaultBandMeta</a> : band_meta
  val <a href="#val-identitygeotransform">identityGeotransform</a> : geotransform
  val <a href="#val-northupgeotransform">northUpGeotransform</a> : {
    <a href="#fld-northupgeotransform.originx">originX</a> : real,
    <a href="#fld-northupgeotransform.originy">originY</a> : real,
    <a href="#fld-northupgeotransform.pixelwidth">pixelWidth</a> : real,
    <a href="#fld-northupgeotransform.pixelheightabs">pixelHeightAbs</a> : real
  } -&gt; geotransform
  val <a href="#val-make">make</a> : {
    <a href="#fld-make.width">width</a> : int,
    <a href="#fld-make.height">height</a> : int,
    <a href="#fld-make.geotransform">geotransform</a> : geotransform,
    <a href="#fld-make.crs">crs</a> : Crs.t option,
    <a href="#fld-make.bands">bands</a> : band_data vector,
    <a href="#fld-make.meta">meta</a> : band_meta vector option,
    <a href="#fld-make.overviews">overviews</a> : t list
  } -&gt; t
  val <a href="#val-makewithlimits">makeWithLimits</a> : limits -&gt; {
    <a href="#fld-makewithlimits.width">width</a> : int,
    <a href="#fld-makewithlimits.height">height</a> : int,
    <a href="#fld-makewithlimits.geotransform">geotransform</a> : geotransform,
    <a href="#fld-makewithlimits.crs">crs</a> : Crs.t option,
    <a href="#fld-makewithlimits.bands">bands</a> : band_data vector,
    <a href="#fld-makewithlimits.meta">meta</a> : band_meta vector option,
    <a href="#fld-makewithlimits.overviews">overviews</a> : t list
  } -&gt; t
  val <a href="#val-tabulate">tabulate</a> : {
    <a href="#fld-tabulate.width">width</a> : int,
    <a href="#fld-tabulate.height">height</a> : int,
    <a href="#fld-tabulate.bandcount">bandCount</a> : int,
    <a href="#fld-tabulate.bandtype">bandType</a> : band_type,
    <a href="#fld-tabulate.geotransform">geotransform</a> : geotransform,
    <a href="#fld-tabulate.crs">crs</a> : Crs.t option,
    <a href="#fld-tabulate.nodata">noData</a> : real option
  } -&gt; (int * int * int -&gt; real) -&gt; t
  val <a href="#val-tabulatewithlimits">tabulateWithLimits</a> : limits -&gt; {
    <a href="#fld-tabulatewithlimits.width">width</a> : int,
    <a href="#fld-tabulatewithlimits.height">height</a> : int,
    <a href="#fld-tabulatewithlimits.bandcount">bandCount</a> : int,
    <a href="#fld-tabulatewithlimits.bandtype">bandType</a> : band_type,
    <a href="#fld-tabulatewithlimits.geotransform">geotransform</a> : geotransform,
    <a href="#fld-tabulatewithlimits.crs">crs</a> : Crs.t option,
    <a href="#fld-tabulatewithlimits.nodata">noData</a> : real option
  } -&gt; (int * int * int -&gt; real) -&gt; t
  val <a href="#val-constant">constant</a> : {
    <a href="#fld-constant.width">width</a> : int,
    <a href="#fld-constant.height">height</a> : int,
    <a href="#fld-constant.bandcount">bandCount</a> : int,
    <a href="#fld-constant.bandtype">bandType</a> : band_type,
    <a href="#fld-constant.geotransform">geotransform</a> : geotransform,
    <a href="#fld-constant.crs">crs</a> : Crs.t option,
    <a href="#fld-constant.nodata">noData</a> : real option,
    <a href="#fld-constant.value">value</a> : real
  } -&gt; t
  val <a href="#val-fromrawbands">fromRawBands</a> : {
    <a href="#fld-fromrawbands.raw">raw</a> : Tiff.raw_bands,
    <a href="#fld-fromrawbands.geotransform">geotransform</a> : geotransform,
    <a href="#fld-fromrawbands.crs">crs</a> : Crs.t option,
    <a href="#fld-fromrawbands.nodata">noData</a> : real option vector option
  } -&gt; t
  val <a href="#val-torawbands">toRawBands</a> : t -&gt; Tiff.raw_bands
  val <a href="#val-width">width</a> : t -&gt; int
  val <a href="#val-height">height</a> : t -&gt; int
  val <a href="#val-bandcount">bandCount</a> : t -&gt; int
  val <a href="#val-bandtype">bandType</a> : band_data -&gt; band_type
  val <a href="#val-bandtypes">bandTypes</a> : t -&gt; band_type vector
  val <a href="#val-bandlength">bandLength</a> : band_data -&gt; int
  val <a href="#val-bandtypename">bandTypeName</a> : band_type -&gt; string
  val <a href="#val-geotransform">geotransform</a> : t -&gt; geotransform
  val <a href="#val-withgeotransform">withGeotransform</a> : geotransform -&gt; t -&gt; t
  val <a href="#val-crs">crs</a> : t -&gt; Crs.t option
  val <a href="#val-withcrs">withCrs</a> : Crs.t option -&gt; t -&gt; t
  val <a href="#val-bands">bands</a> : t -&gt; band_data vector
  val <a href="#val-band">band</a> : t * int -&gt; band_data
  val <a href="#val-withbands">withBands</a> : band_data vector -&gt; t -&gt; t
  val <a href="#val-bandmeta">bandMeta</a> : t * int -&gt; band_meta
  val <a href="#val-withbandmeta">withBandMeta</a> : int * band_meta -&gt; t -&gt; t
  val <a href="#val-nodata">noData</a> : t * int -&gt; real option
  val <a href="#val-withnodata">withNoData</a> : int * real option -&gt; t -&gt; t
  val <a href="#val-overviews">overviews</a> : t -&gt; t list
  val <a href="#val-withoverviews">withOverviews</a> : t list -&gt; t -&gt; t
  val <a href="#val-buildoverviews">buildOverviews</a> : t * int list -&gt; t
  val <a href="#val-getsample">getSample</a> : t * int * int * int -&gt; real
  val <a href="#val-getscaled">getScaled</a> : t * int * int * int -&gt; real option
  val <a href="#val-isnodatavalue">isNoDataValue</a> : real option * real -&gt; bool
  val <a href="#val-isnodata">isNoData</a> : t * int * int * int -&gt; bool
  val <a href="#val-setsample">setSample</a> : t * int * int * int * real -&gt; t
  val <a href="#val-mapband">mapBand</a> : int * (int * int * real -&gt; real) -&gt; t -&gt; t
  val <a href="#val-getbandreals">getBandReals</a> : t * int -&gt; real vector
  val <a href="#val-pixeltoworld">pixelToWorld</a> : geotransform -&gt; real * real -&gt; real * real
  val <a href="#val-pixelcentertoworld">pixelCenterToWorld</a> : geotransform -&gt; int * int -&gt; real * real
  val <a href="#val-worldtopixel">worldToPixel</a> : geotransform -&gt; real * real -&gt; real * real
  val <a href="#val-bounds">bounds</a> : t -&gt; GeoGeom.bbox
  val <a href="#val-toimage">toImage</a> : t -&gt; Image.t
  val <a href="#val-fromimage">fromImage</a> : {
    <a href="#fld-fromimage.image">image</a> : Image.t,
    <a href="#fld-fromimage.geotransform">geotransform</a> : geotransform,
    <a href="#fld-fromimage.crs">crs</a> : Crs.t option,
    <a href="#fld-fromimage.nodata">noData</a> : real option
  } -&gt; t
end
</pre>

## Types

### <a name="type-band_type"></a>`band_type`

```sml
datatype band_type =
    U8
  | S8
  | U16
  | S16
  | U32
  | S32
  | F32
  | F64
```

Sample storage element type across 8/16/32-bit integers and 32/64-bit floats.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-u8"></a>`U8` |  | Unsigned 8-bit integer samples. |
| <a name="con-s8"></a>`S8` |  | Signed 8-bit integer samples. |
| <a name="con-u16"></a>`U16` |  | Unsigned 16-bit integer samples. |
| <a name="con-s16"></a>`S16` |  | Signed 16-bit integer samples. |
| <a name="con-u32"></a>`U32` |  | Unsigned 32-bit integer samples. |
| <a name="con-s32"></a>`S32` |  | Signed 32-bit integer samples. |
| <a name="con-f32"></a>`F32` |  | IEEE-754 32-bit floating-point samples. |
| <a name="con-f64"></a>`F64` |  | IEEE-754 64-bit floating-point samples. |

### <a name="type-band_data"></a>`band_data`

```sml
datatype band_data = datatype Tiff.band_data
```

Typed single-band sample vector shared directly with [`Tiff.band_data`](../../tiff/sig/TIFF.md#type-band_data).

### <a name="type-geotransform"></a>`geotransform`

```sml
type geotransform = {
  originX : real,
  pixelWidth : real,
  rotX : real,
  originY : real,
  rotY : real,
  pixelHeight : real
}
```

Six-parameter GDAL affine geotransform mapping pixel `(col, row)` to world `(x, y)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-geotransform.originx"></a>`originX` | `real` | World X coordinate of upper-left corner of pixel `(0, 0)`. |
| <a name="fld-geotransform.pixelwidth"></a>`pixelWidth` | `real` | East-west pixel spacing (typically positive). |
| <a name="fld-geotransform.rotx"></a>`rotX` | `real` | Row rotation term `dX / dRow`. |
| <a name="fld-geotransform.originy"></a>`originY` | `real` | World Y coordinate of upper-left corner of pixel `(0, 0)`. |
| <a name="fld-geotransform.roty"></a>`rotY` | `real` | Column rotation term `dY / dCol`. |
| <a name="fld-geotransform.pixelheight"></a>`pixelHeight` | `real` | North-south pixel spacing (typically negative for north-up rasters). |

### <a name="type-band_meta"></a>`band_meta`

```sml
type band_meta = {
  name : string option,
  noData : real option,
  scale : real,
  offset : real,
  unit : string option
}
```

Per-band semantic metadata including NoData sentinel and linear calibration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-band_meta.name"></a>`name` | `string option` |  |
| <a name="fld-band_meta.nodata"></a>`noData` | `real option` |  |
| <a name="fld-band_meta.scale"></a>`scale` | `real` |  |
| <a name="fld-band_meta.offset"></a>`offset` | `real` |  |
| <a name="fld-band_meta.unit"></a>`unit` | `string option` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxWidth : int,
  maxHeight : int,
  maxPixels : int,
  maxBands : int,
  maxTotalSamples : int,
  maxInputBytes : int
}
```

Pre-allocation resource bounds enforced before raster buffer allocation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxwidth"></a>`maxWidth` | `int` |  |
| <a name="fld-limits.maxheight"></a>`maxHeight` | `int` |  |
| <a name="fld-limits.maxpixels"></a>`maxPixels` | `int` |  |
| <a name="fld-limits.maxbands"></a>`maxBands` | `int` |  |
| <a name="fld-limits.maxtotalsamples"></a>`maxTotalSamples` | `int` |  |
| <a name="fld-limits.maxinputbytes"></a>`maxInputBytes` | `int` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable multi-band georeferenced raster grid with optional CRS and overviews.

## Limits and defaults

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default resource bounds (`65535x65535`, 16M pixels, 256 bands, 16M samples, 64 MiB input).

**Example** `#maxBands defaultLimits = 256 andalso #maxPixels defaultLimits > 0`

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Strict resource bounds suitable for untrusted inputs inside a 16 MiB VM heap.

**Example** `#maxPixels strictLimits < #maxPixels defaultLimits`

### <a name="val-fromtifflimits"></a>`fromTiffLimits`

```sml
val fromTiffLimits : Tiff.limits -> limits
```

`fromTiffLimits lim` derives raster limits bounded by [`Tiff.limits`](../../tiff/sig/TIFF.md#type-limits).

### <a name="val-totifflimits"></a>`toTiffLimits`

```sml
val toTiffLimits : limits -> Tiff.limits
```

`toTiffLimits lim` converts raster limits into [`Tiff.limits`](../../tiff/sig/TIFF.md#type-limits).

### <a name="val-fromgislimits"></a>`fromGisLimits`

```sml
val fromGisLimits : GisLimits.limits -> limits
```

`fromGisLimits lim` derives raster limits bounded by [`GisLimits.limits`](../../gis/sig/GIS_LIMITS.md#type-limits).

### <a name="val-checkdimensions"></a>`checkDimensions`

```sml
val checkDimensions : limits * int * int * int -> unit
```

`checkDimensions (lim, w, h, bands)` validates positive dimensions and prevents overflow/OOM.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `LimitExceeded` or `InvalidGeometry` when invalid.

### <a name="val-defaultbandmeta"></a>`defaultBandMeta`

```sml
val defaultBandMeta : band_meta
```

Default band metadata (`scale = 1.0`, `offset = 0.0`, `noData = NONE`).

**Example** `Real.== (#scale defaultBandMeta, 1.0) andalso Real.== (#offset defaultBandMeta, 0.0)`

### <a name="val-identitygeotransform"></a>`identityGeotransform`

```sml
val identityGeotransform : geotransform
```

Identity north-up geotransform with origin `(0, 0)` and unit pixel size `(1, ~1)`.

### <a name="val-northupgeotransform"></a>`northUpGeotransform`

```sml
val northUpGeotransform : {
  originX : real,
  originY : real,
  pixelWidth : real,
  pixelHeightAbs : real
} -> geotransform
```

`northUpGeotransform spec` constructs an unrotated north-up geotransform.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if spacings are non-positive or non-finite.

**Example** `Real.== (#pixelHeight (northUpGeotransform {originX = 10.0, originY = 20.0, pixelWidth = 2.0, pixelHeightAbs = 5.0}), ~5.0)`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-northupgeotransform.originx"></a>`originX` | `real` |  |
| <a name="fld-northupgeotransform.originy"></a>`originY` | `real` |  |
| <a name="fld-northupgeotransform.pixelwidth"></a>`pixelWidth` | `real` |  |
| <a name="fld-northupgeotransform.pixelheightabs"></a>`pixelHeightAbs` | `real` |  |

## Constructors

### <a name="val-make"></a>`make`

```sml
val make : {
  width : int,
  height : int,
  geotransform : geotransform,
  crs : Crs.t option,
  bands : band_data vector,
  meta : band_meta vector option,
  overviews : t list
} -> t
```

`make spec` constructs and validates a multi-band raster using [`defaultLimits`](#val-defaultlimits).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if dimensions, band lengths, geotransform, or limits are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-make.width"></a>`width` | `int` |  |
| <a name="fld-make.height"></a>`height` | `int` |  |
| <a name="fld-make.geotransform"></a>`geotransform` | `geotransform` |  |
| <a name="fld-make.crs"></a>`crs` | `Crs.t option` |  |
| <a name="fld-make.bands"></a>`bands` | `band_data vector` |  |
| <a name="fld-make.meta"></a>`meta` | `band_meta vector option` |  |
| <a name="fld-make.overviews"></a>`overviews` | `t list` |  |

### <a name="val-makewithlimits"></a>`makeWithLimits`

```sml
val makeWithLimits : limits -> {
  width : int,
  height : int,
  geotransform : geotransform,
  crs : Crs.t option,
  bands : band_data vector,
  meta : band_meta vector option,
  overviews : t list
} -> t
```

`makeWithLimits lim spec` constructs and validates a multi-band raster under `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `LimitExceeded` or `InvalidGeometry` on invalid inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makewithlimits.width"></a>`width` | `int` |  |
| <a name="fld-makewithlimits.height"></a>`height` | `int` |  |
| <a name="fld-makewithlimits.geotransform"></a>`geotransform` | `geotransform` |  |
| <a name="fld-makewithlimits.crs"></a>`crs` | `Crs.t option` |  |
| <a name="fld-makewithlimits.bands"></a>`bands` | `band_data vector` |  |
| <a name="fld-makewithlimits.meta"></a>`meta` | `band_meta vector option` |  |
| <a name="fld-makewithlimits.overviews"></a>`overviews` | `t list` |  |

### <a name="val-tabulate"></a>`tabulate`

```sml
val tabulate : {
  width : int,
  height : int,
  bandCount : int,
  bandType : band_type,
  geotransform : geotransform,
  crs : Crs.t option,
  noData : real option
} -> (int * int * int -> real) -> t
```

`tabulate spec f` builds a raster by evaluating `f (bandIdx, col, row)` under [`defaultLimits`](#val-defaultlimits).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `LimitExceeded` or `InvalidGeometry` on invalid dimensions.

**Example** `let val r = tabulate {width = 3, height = 2, bandCount = 1, bandType = F32, geotransform = identityGeotransform, crs = NONE, noData = NONE} (fn (_, x, y) => Real.fromInt (x + y * 10)) in Real.== (getSample (r, 0, 2, 1), 12.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tabulate.width"></a>`width` | `int` |  |
| <a name="fld-tabulate.height"></a>`height` | `int` |  |
| <a name="fld-tabulate.bandcount"></a>`bandCount` | `int` |  |
| <a name="fld-tabulate.bandtype"></a>`bandType` | `band_type` |  |
| <a name="fld-tabulate.geotransform"></a>`geotransform` | `geotransform` |  |
| <a name="fld-tabulate.crs"></a>`crs` | `Crs.t option` |  |
| <a name="fld-tabulate.nodata"></a>`noData` | `real option` |  |

### <a name="val-tabulatewithlimits"></a>`tabulateWithLimits`

```sml
val tabulateWithLimits : limits -> {
  width : int,
  height : int,
  bandCount : int,
  bandType : band_type,
  geotransform : geotransform,
  crs : Crs.t option,
  noData : real option
} -> (int * int * int -> real) -> t
```

`tabulateWithLimits lim spec f` builds a raster by evaluating `f (bandIdx, col, row)` under `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `LimitExceeded` or `InvalidGeometry` on invalid dimensions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tabulatewithlimits.width"></a>`width` | `int` |  |
| <a name="fld-tabulatewithlimits.height"></a>`height` | `int` |  |
| <a name="fld-tabulatewithlimits.bandcount"></a>`bandCount` | `int` |  |
| <a name="fld-tabulatewithlimits.bandtype"></a>`bandType` | `band_type` |  |
| <a name="fld-tabulatewithlimits.geotransform"></a>`geotransform` | `geotransform` |  |
| <a name="fld-tabulatewithlimits.crs"></a>`crs` | `Crs.t option` |  |
| <a name="fld-tabulatewithlimits.nodata"></a>`noData` | `real option` |  |

### <a name="val-constant"></a>`constant`

```sml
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
```

`constant spec` creates a uniform raster filled with `value`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `LimitExceeded` or `InvalidGeometry` on invalid dimensions.

**Example** `let val r = constant {width = 2, height = 2, bandCount = 1, bandType = U8, geotransform = identityGeotransform, crs = NONE, noData = NONE, value = 42.0} in Real.== (getSample (r, 0, 1, 1), 42.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-constant.width"></a>`width` | `int` |  |
| <a name="fld-constant.height"></a>`height` | `int` |  |
| <a name="fld-constant.bandcount"></a>`bandCount` | `int` |  |
| <a name="fld-constant.bandtype"></a>`bandType` | `band_type` |  |
| <a name="fld-constant.geotransform"></a>`geotransform` | `geotransform` |  |
| <a name="fld-constant.crs"></a>`crs` | `Crs.t option` |  |
| <a name="fld-constant.nodata"></a>`noData` | `real option` |  |
| <a name="fld-constant.value"></a>`value` | `real` |  |

### <a name="val-fromrawbands"></a>`fromRawBands`

```sml
val fromRawBands : {
  raw : Tiff.raw_bands,
  geotransform : geotransform,
  crs : Crs.t option,
  noData : real option vector option
} -> t
```

`fromRawBands spec` wraps [`Tiff.raw_bands`](../../tiff/sig/TIFF.md#type-raw_bands) with geotransform, CRS, and optional NoData values.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid dimensions, mismatched band lengths, or limit violations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromrawbands.raw"></a>`raw` | `Tiff.raw_bands` |  |
| <a name="fld-fromrawbands.geotransform"></a>`geotransform` | `geotransform` |  |
| <a name="fld-fromrawbands.crs"></a>`crs` | `Crs.t option` |  |
| <a name="fld-fromrawbands.nodata"></a>`noData` | `real option vector option` |  |

### <a name="val-torawbands"></a>`toRawBands`

```sml
val toRawBands : t -> Tiff.raw_bands
```

`toRawBands r` exports the bands of `r` as [`Tiff.raw_bands`](../../tiff/sig/TIFF.md#type-raw_bands).

## Queries and metadata

### <a name="val-width"></a>`width`

```sml
val width : t -> int
```

`width r` returns the number of columns in `r`.

**Example** `width (constant {width = 4, height = 3, bandCount = 1, bandType = U8, geotransform = identityGeotransform, crs = NONE, noData = NONE, value = 0.0}) = 4`

### <a name="val-height"></a>`height`

```sml
val height : t -> int
```

`height r` returns the number of rows in `r`.

### <a name="val-bandcount"></a>`bandCount`

```sml
val bandCount : t -> int
```

`bandCount r` returns the number of bands in `r`.

### <a name="val-bandtype"></a>`bandType`

```sml
val bandType : band_data -> band_type
```

`bandType bd` returns the [`band_type`](#type-band_type) tag of `bd`.

**Example** `bandType (BandF32 (Vector.fromList [1.0])) = F32`

### <a name="val-bandtypes"></a>`bandTypes`

```sml
val bandTypes : t -> band_type vector
```

`bandTypes r` returns the vector of [`band_type`](#type-band_type) tags across all bands of `r`.

### <a name="val-bandlength"></a>`bandLength`

```sml
val bandLength : band_data -> int
```

`bandLength bd` returns the number of samples in `bd`.

### <a name="val-bandtypename"></a>`bandTypeName`

```sml
val bandTypeName : band_type -> string
```

`bandTypeName bt` returns a short canonical name (`"U8"`, `"F32"`, etc.) for `bt`.

**Example** `bandTypeName S16 = "S16"`

### <a name="val-geotransform"></a>`geotransform`

```sml
val geotransform : t -> geotransform
```

`geotransform r` returns the 6-parameter affine geotransform of `r`.

### <a name="val-withgeotransform"></a>`withGeotransform`

```sml
val withGeotransform : geotransform -> t -> t
```

`withGeotransform gt r` returns `r` with its geotransform replaced by `gt`.

### <a name="val-crs"></a>`crs`

```sml
val crs : t -> Crs.t option
```

`crs r` returns the optional CRS attached to `r`.

### <a name="val-withcrs"></a>`withCrs`

```sml
val withCrs : Crs.t option -> t -> t
```

`withCrs c r` returns `r` with its CRS replaced by `c`.

### <a name="val-bands"></a>`bands`

```sml
val bands : t -> band_data vector
```

`bands r` returns all sample band vectors of `r`.

### <a name="val-band"></a>`band`

```sml
val band : t * int -> band_data
```

`band (r, idx)` returns band `idx` of `r`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `idx` is out of range.

### <a name="val-withbands"></a>`withBands`

```sml
val withBands : band_data vector -> t -> t
```

`withBands bs r` returns `r` with its sample bands replaced by `bs`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if band count or sample counts do not match `r`.

### <a name="val-bandmeta"></a>`bandMeta`

```sml
val bandMeta : t * int -> band_meta
```

`bandMeta (r, idx)` returns the [`band_meta`](#type-band_meta) of band `idx`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `idx` is out of range.

### <a name="val-withbandmeta"></a>`withBandMeta`

```sml
val withBandMeta : int * band_meta -> t -> t
```

`withBandMeta (idx, m) r` replaces the metadata of band `idx`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `idx` is out of range.

### <a name="val-nodata"></a>`noData`

```sml
val noData : t * int -> real option
```

`noData (r, idx)` returns the optional NoData sentinel of band `idx`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `idx` is out of range.

### <a name="val-withnodata"></a>`withNoData`

```sml
val withNoData : int * real option -> t -> t
```

`withNoData (idx, nd) r` replaces the NoData sentinel of band `idx`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `idx` is out of range.

### <a name="val-overviews"></a>`overviews`

```sml
val overviews : t -> t list
```

`overviews r` returns the list of overview rasters attached to `r`.

### <a name="val-withoverviews"></a>`withOverviews`

```sml
val withOverviews : t list -> t -> t
```

`withOverviews ovs r` attaches overview list `ovs` to `r`.

### <a name="val-buildoverviews"></a>`buildOverviews`

```sml
val buildOverviews : t * int list -> t
```

`buildOverviews (r, factors)` generates 2x2-averaged overview rasters for positive integer factors `>= 2`.

Ignores NoData cells when averaging and falls back to NoData if an entire block is NoData.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if any factor is `< 2`.

## Pixel access and updates

### <a name="val-getsample"></a>`getSample`

```sml
val getSample : t * int * int * int -> real
```

`getSample (r, bandIdx, col, row)` reads the sample at `(col, row)` in `bandIdx` as [`real`](../../basis/sig/REAL.md#val-fromint).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `bandIdx`, `col`, or `row` is out of range.

### <a name="val-getscaled"></a>`getScaled`

```sml
val getScaled : t * int * int * int -> real option
```

`getScaled (r, bandIdx, col, row)` returns `NONE` at NoData cells or `SOME (sample * scale + offset)`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `bandIdx`, `col`, or `row` is out of range.

### <a name="val-isnodatavalue"></a>`isNoDataValue`

```sml
val isNoDataValue : real option * real -> bool
```

`isNoDataValue (ndOpt, v)` tests whether sample `v` matches `ndOpt` (handling `NaN`).

**Example** `isNoDataValue (SOME ~9999.0, ~9999.0) andalso not (isNoDataValue (SOME ~9999.0, 1.0))`

### <a name="val-isnodata"></a>`isNoData`

```sml
val isNoData : t * int * int * int -> bool
```

`isNoData (r, bandIdx, col, row)` returns `true` iff pixel `(col, row)` in `bandIdx` is NoData.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `bandIdx`, `col`, or `row` is out of range.

### <a name="val-setsample"></a>`setSample`

```sml
val setSample : t * int * int * int * real -> t
```

`setSample (r, bandIdx, col, row, v)` returns a raster with sample `(col, row)` of `bandIdx` set to `v`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if indices are out of range.

### <a name="val-mapband"></a>`mapBand`

```sml
val mapBand : int * (int * int * real -> real) -> t -> t
```

`mapBand (bandIdx, f) r` transforms every pixel `(col, row, v)` of `bandIdx` via `f`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `bandIdx` is out of range.

### <a name="val-getbandreals"></a>`getBandReals`

```sml
val getBandReals : t * int -> real vector
```

`getBandReals (r, bandIdx)` extracts all samples of `bandIdx` as a row-major `real vector`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `bandIdx` is out of range.

## Coordinate transforms and spatial extent

### <a name="val-pixeltoworld"></a>`pixelToWorld`

```sml
val pixelToWorld : geotransform -> real * real -> real * real
```

`pixelToWorld gt (col, row)` transforms continuous pixel coordinates `(col, row)` to world `(x, y)`.

Pixel `(0.0, 0.0)` is the upper-left corner of pixel `(0, 0)`, and `(0.5, 0.5)` is its center.

**Example** `let val gt = northUpGeotransform {originX = 100.0, originY = 200.0, pixelWidth = 10.0, pixelHeightAbs = 10.0} val (wx, wy) = pixelToWorld gt (2.0, 3.0) in Real.== (wx, 120.0) andalso Real.== (wy, 170.0) end`

### <a name="val-pixelcentertoworld"></a>`pixelCenterToWorld`

```sml
val pixelCenterToWorld : geotransform -> int * int -> real * real
```

`pixelCenterToWorld gt (col, row)` transforms integer pixel index `(col, row)` via center `(col + 0.5, row + 0.5)`.

**Example** `let val gt = northUpGeotransform {originX = 100.0, originY = 200.0, pixelWidth = 10.0, pixelHeightAbs = 10.0} val (wx, wy) = pixelCenterToWorld gt (0, 0) in Real.== (wx, 105.0) andalso Real.== (wy, 195.0) end`

### <a name="val-worldtopixel"></a>`worldToPixel`

```sml
val worldToPixel : geotransform -> real * real -> real * real
```

`worldToPixel gt (x, y)` applies the inverse affine transform to map world `(x, y)` to `(col, row)`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `TopologyError` if the affine matrix is singular or non-finite.

**Example** `let val gt = northUpGeotransform {originX = 100.0, originY = 200.0, pixelWidth = 10.0, pixelHeightAbs = 10.0} val (c, r) = worldToPixel gt (125.0, 165.0) in Real.abs (c - 2.5) < 1.0e~12 andalso Real.abs (r - 3.5) < 1.0e~12 end`

### <a name="val-bounds"></a>`bounds`

```sml
val bounds : t -> GeoGeom.bbox
```

`bounds r` returns the tight world-coordinate bounding box covering all four raster corners.

**Example** `let val r = constant {width = 4, height = 3, bandCount = 1, bandType = U8, geotransform = northUpGeotransform {originX = 10.0, originY = 30.0, pixelWidth = 2.0, pixelHeightAbs = 5.0}, crs = NONE, noData = NONE, value = 1.0} val b = bounds r in Real.== (#minX b, 10.0) andalso Real.== (#maxX b, 18.0) andalso Real.== (#minY b, 15.0) andalso Real.== (#maxY b, 30.0) end`

## Lossless \`Image.t\` bridges

### <a name="val-toimage"></a>`toImage`

```sml
val toImage : t -> Image.t
```

`toImage r` converts a 1..4-band raster `r` into an [`Image.t`](../../image/sig/IMAGE.md#type-t).

Maps [`U8`](#con-u8) to `Gray8`/`GrayAlpha8`/`Rgb8`/`Rgba8`, [`U16`](#con-u16) to `Gray16`..`Rgba16`,
[`S8`](#con-s8)/[`S16`](#con-s16)/[`F32`](#con-f32) to `Float32x4`, and [`U32`](#con-u32)/[`S32`](#con-s32)/[`F64`](#con-f64) to `Float64x4`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `bandCount r > 4`.

**Example** `let val r = constant {width = 2, height = 2, bandCount = 3, bandType = U8, geotransform = identityGeotransform, crs = NONE, noData = NONE, value = 200.0} val img = toImage r in Image.width img = 2 andalso #1 (Image.getRgba8 (img, 0, 0)) = 0w200 end`

### <a name="val-fromimage"></a>`fromImage`

```sml
val fromImage : {
  image : Image.t,
  geotransform : geotransform,
  crs : Crs.t option,
  noData : real option
} -> t
```

`fromImage spec` wraps an [`Image.t`](../../image/sig/IMAGE.md#type-t) into a georeferenced [`GeoRaster.t`](#type-t).

Preserves exact pixel values for 8-bit, 16-bit, `Float32x4`, and `Float64x4` images.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromimage.image"></a>`image` | `Image.t` |  |
| <a name="fld-fromimage.geotransform"></a>`geotransform` | `geotransform` |  |
| <a name="fld-fromimage.crs"></a>`crs` | `Crs.t option` |  |
| <a name="fld-fromimage.nodata"></a>`noData` | `real option` |  |

## See also

[`GEO_TIFF`](../sig/GEO_TIFF.md), [`ASCII_GRID`](../sig/ASCII_GRID.md), `TIFF`, `IMAGE`, `CRS`

---

<sub>Generated by runedoc from lib/gis/raster/geo\_raster\_sig.sml; do not edit.</sub>
