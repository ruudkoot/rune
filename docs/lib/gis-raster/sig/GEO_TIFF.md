# signature GEO_TIFF

[Geospatial Raster](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_TIFF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 49 of 49 entries documented |
| Tests | not listed |
| Source | [lib/gis/raster/geotiff\_sig.sml](../../../../lib/gis/raster/geotiff_sig.sml) |

## Synopsis

```sml
signature GEO_TIFF
structure GeoTiff :> GEO_TIFF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoTiff`](../str/GeoTiff.md) | OGC GeoTIFF 1.1 (19-008r4) and Cloud-Optimized GeoTIFF (COG) codec, GeoKey/CRS mapper, O(1) spatial-bbox tile reader, and PROJ shift-grid loader (docs/plans/lib/gis.md, M13). | [lib/gis/raster/geotiff.sml](../../../../lib/gis/raster/geotiff.sml) |

OGC GeoTIFF 1.1 (19-008r4) and Cloud-Optimized GeoTIFF (COG) codec,
GeoKey/CRS mapper, O(1) spatial-bbox tile reader, and PROJ shift-grid
loader for `lib/gis/raster`.

## Contents

[Types](#types) &middot;
[Well-known TIFF/GeoTIFF tag IDs and defaults](#well-known-tiffgeotiff-tag-ids-and-defaults) &middot;
[GeoKey and CRS codecs](#geokey-and-crs-codecs) &middot;
[Full GeoTIFF / COG readers and writers](#full-geotiff--cog-readers-and-writers) &middot;
[COG validation](#cog-validation) &middot;
[O(1) Windowed spatial-bbox tile reader](#o1-windowed-spatial-bbox-tile-reader) &middot;
[PROJ GeoTIFF shift-grid loader](#proj-geotiff-shift-grid-loader)

## Interface

<pre>
signature GEO_TIFF =
sig
  datatype <a href="#type-raster_type">raster_type</a> =
      <a href="#con-pixelisarea">PixelIsArea</a>
    | <a href="#con-pixelispoint">PixelIsPoint</a>
  datatype <a href="#type-geokey_value">geokey_value</a> =
      <a href="#con-gkshort">GkShort</a> of int
    | <a href="#con-gkdoubles">GkDoubles</a> of real list
    | <a href="#con-gkascii">GkAscii</a> of string
  type <a href="#type-geokey">geokey</a> = {
    <a href="#fld-geokey.keyid">keyId</a> : int,
    <a href="#fld-geokey.value">value</a> : geokey_value
  }
  type <a href="#type-rpc_model">rpc_model</a> = {
    <a href="#fld-rpc_model.errbias">errBias</a> : real,
    <a href="#fld-rpc_model.errrand">errRand</a> : real,
    <a href="#fld-rpc_model.lineoffset">lineOffset</a> : real,
    <a href="#fld-rpc_model.sampleoffset">sampleOffset</a> : real,
    <a href="#fld-rpc_model.latoffset">latOffset</a> : real,
    <a href="#fld-rpc_model.lonoffset">lonOffset</a> : real,
    <a href="#fld-rpc_model.heightoffset">heightOffset</a> : real,
    <a href="#fld-rpc_model.linescale">lineScale</a> : real,
    <a href="#fld-rpc_model.samplescale">sampleScale</a> : real,
    <a href="#fld-rpc_model.latscale">latScale</a> : real,
    <a href="#fld-rpc_model.lonscale">lonScale</a> : real,
    <a href="#fld-rpc_model.heightscale">heightScale</a> : real,
    <a href="#fld-rpc_model.linenumcoeff">lineNumCoeff</a> : real vector,
    <a href="#fld-rpc_model.linedencoeff">lineDenCoeff</a> : real vector,
    <a href="#fld-rpc_model.samplenumcoeff">sampleNumCoeff</a> : real vector,
    <a href="#fld-rpc_model.sampledencoeff">sampleDenCoeff</a> : real vector
  }
  type <a href="#type-metadata">metadata</a> = {
    <a href="#fld-metadata.width">width</a> : int,
    <a href="#fld-metadata.height">height</a> : int,
    <a href="#fld-metadata.bandcount">bandCount</a> : int,
    <a href="#fld-metadata.bandtypes">bandTypes</a> : GeoRaster.band_type vector,
    <a href="#fld-metadata.geotransform">geotransform</a> : GeoRaster.geotransform,
    <a href="#fld-metadata.crs">crs</a> : Crs.t option,
    <a href="#fld-metadata.rastertype">rasterType</a> : raster_type,
    <a href="#fld-metadata.nodata">noData</a> : real option,
    <a href="#fld-metadata.gdalmetadata">gdalMetadata</a> : string option,
    <a href="#fld-metadata.rpc">rpc</a> : rpc_model option,
    <a href="#fld-metadata.overviewcount">overviewCount</a> : int
  }
  type <a href="#type-cog_report">cog_report</a> = {
    <a href="#fld-cog_report.isvalid">isValid</a> : bool,
    <a href="#fld-cog_report.pagecount">pageCount</a> : int,
    <a href="#fld-cog_report.istiled">isTiled</a> : bool,
    <a href="#fld-cog_report.hasoverviews">hasOverviews</a> : bool,
    <a href="#fld-cog_report.ifdsbeforedata">ifdsBeforeData</a> : bool,
    <a href="#fld-cog_report.issues">issues</a> : string list
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.byteorder">byteOrder</a> : Tiff.byte_order,
    <a href="#fld-write_options.bigtiff">bigTiff</a> : bool,
    <a href="#fld-write_options.compression">compression</a> : Tiff.compression,
    <a href="#fld-write_options.predictor">predictor</a> : Tiff.predictor,
    <a href="#fld-write_options.tilewidth">tileWidth</a> : int,
    <a href="#fld-write_options.tileheight">tileHeight</a> : int,
    <a href="#fld-write_options.rastertype">rasterType</a> : raster_type,
    <a href="#fld-write_options.overviewfactors">overviewFactors</a> : int list,
    <a href="#fld-write_options.gdalmetadata">gdalMetadata</a> : string option,
    <a href="#fld-write_options.rpc">rpc</a> : rpc_model option
  }
  type <a href="#type-reader">reader</a>
  val <a href="#val-tagmodelpixelscale">tagModelPixelScale</a> : int
  val <a href="#val-tagmodeltiepoint">tagModelTiepoint</a> : int
  val <a href="#val-tagmodeltransformation">tagModelTransformation</a> : int
  val <a href="#val-taggeokeydirectory">tagGeoKeyDirectory</a> : int
  val <a href="#val-taggeodoubleparams">tagGeoDoubleParams</a> : int
  val <a href="#val-taggeoasciiparams">tagGeoAsciiParams</a> : int
  val <a href="#val-taggdalmetadata">tagGdalMetadata</a> : int
  val <a href="#val-taggdalnodata">tagGdalNodata</a> : int
  val <a href="#val-tagrpccoefficient">tagRpcCoefficient</a> : int
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-decodegeokeys">decodeGeoKeys</a> : Tiff.byte_order * Tiff.raw_tag list -&gt; geokey list
  val <a href="#val-encodegeokeys">encodeGeoKeys</a> : Tiff.byte_order * geokey list -&gt; Tiff.raw_tag list
  val <a href="#val-crstogeokeys">crsToGeoKeys</a> : Crs.t * raster_type -&gt; geokey list
  val <a href="#val-geokeystocrs">geoKeysToCrs</a> : geokey list -&gt; Crs.t option
  val <a href="#val-read">read</a> : Word8Vector.vector -&gt; GeoRaster.t
  val <a href="#val-readwithlimits">readWithLimits</a> : GeoRaster.limits -&gt; Word8Vector.vector -&gt; GeoRaster.t
  val <a href="#val-readfile">readFile</a> : string -&gt; GeoRaster.t
  val <a href="#val-readfilewithlimits">readFileWithLimits</a> : GeoRaster.limits -&gt; string -&gt; GeoRaster.t
  val <a href="#val-readfromsource">readFromSource</a> : GeoRaster.limits -&gt; ByteSource.source -&gt; GeoRaster.t
  val <a href="#val-write">write</a> : GeoRaster.t -&gt; Word8Vector.vector
  val <a href="#val-writewith">writeWith</a> : write_options -&gt; GeoRaster.t -&gt; Word8Vector.vector
  val <a href="#val-writefile">writeFile</a> : string * GeoRaster.t -&gt; unit
  val <a href="#val-writecog">writeCog</a> : GeoRaster.t -&gt; Word8Vector.vector
  val <a href="#val-writecogwith">writeCogWith</a> : write_options -&gt; GeoRaster.t -&gt; Word8Vector.vector
  val <a href="#val-writecogfile">writeCogFile</a> : string * GeoRaster.t -&gt; unit
  val <a href="#val-writecogtosink">writeCogToSink</a> : write_options -&gt; ByteSink.sink -&gt; GeoRaster.t -&gt; unit
  val <a href="#val-validatecog">validateCog</a> : Word8Vector.vector -&gt; cog_report
  val <a href="#val-validatecogsource">validateCogSource</a> : ByteSource.source -&gt; cog_report
  val <a href="#val-validatecogfile">validateCogFile</a> : string -&gt; cog_report
  val <a href="#val-openreader">openReader</a> : string -&gt; reader
  val <a href="#val-openreaderwithlimits">openReaderWithLimits</a> : GeoRaster.limits -&gt; string -&gt; reader
  val <a href="#val-openreaderfromsource">openReaderFromSource</a> : GeoRaster.limits -&gt; ByteSource.source -&gt; reader
  val <a href="#val-readermetadata">readerMetadata</a> : reader -&gt; metadata
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-readwindowbbox">readWindowBbox</a> : reader * GeoGeom.bbox -&gt; GeoRaster.t
  val <a href="#val-readwindowbboxatresolution">readWindowBboxAtResolution</a> :
    reader * GeoGeom.bbox * {<a href="#fld-readwindowbboxatresolution.targetpixelwidth">targetPixelWidth</a> : real, <a href="#fld-readwindowbboxatresolution.targetpixelheight">targetPixelHeight</a> : real} option -&gt; GeoRaster.t
  val <a href="#val-readwindowpixels">readWindowPixels</a> : reader * int * Image.rect -&gt; GeoRaster.t
  val <a href="#val-loadshiftgrid">loadShiftGrid</a> : Word8Vector.vector -&gt; Proj.shift_grid
  val <a href="#val-loadshiftgridwithlimits">loadShiftGridWithLimits</a> : GeoRaster.limits -&gt; Word8Vector.vector -&gt; Proj.shift_grid
  val <a href="#val-loadshiftgridfromsource">loadShiftGridFromSource</a> : GeoRaster.limits -&gt; ByteSource.source -&gt; Proj.shift_grid
  val <a href="#val-loadshiftgridfile">loadShiftGridFile</a> : string -&gt; Proj.shift_grid
end
</pre>

## Types

### <a name="type-raster_type"></a>`raster_type`

```sml
datatype raster_type =
    PixelIsArea
  | PixelIsPoint
```

Pixel-to-space tiepoint alignment convention (`GTRasterTypeGeoKey = 1025`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pixelisarea"></a>`PixelIsArea` |  | Tiepoint `(0, 0)` corresponds to the upper-left corner of pixel `(0, 0)`. |
| <a name="con-pixelispoint"></a>`PixelIsPoint` |  | Tiepoint `(0, 0)` corresponds to the center of pixel `(0, 0)`. |

### <a name="type-geokey_value"></a>`geokey_value`

```sml
datatype geokey_value =
    GkShort of int
  | GkDoubles of real list
  | GkAscii of string
```

Typed payload value stored in a GeoTIFF GeoKey entry.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gkshort"></a>`GkShort` | `int` |  |
| <a name="con-gkdoubles"></a>`GkDoubles` | `real list` |  |
| <a name="con-gkascii"></a>`GkAscii` | `string` |  |

### <a name="type-geokey"></a>`geokey`

```sml
type geokey = {
  keyId : int,
  value : geokey_value
}
```

A single GeoTIFF 1.1 GeoKey entry pairing its numeric key ID with its typed value.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-geokey.keyid"></a>`keyId` | `int` |  |
| <a name="fld-geokey.value"></a>`value` | `geokey_value` |  |

### <a name="type-rpc_model"></a>`rpc_model`

```sml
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
```

Rational Polynomial Coefficients (RPC, tag `50844`) sensor model parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rpc_model.errbias"></a>`errBias` | `real` |  |
| <a name="fld-rpc_model.errrand"></a>`errRand` | `real` |  |
| <a name="fld-rpc_model.lineoffset"></a>`lineOffset` | `real` |  |
| <a name="fld-rpc_model.sampleoffset"></a>`sampleOffset` | `real` |  |
| <a name="fld-rpc_model.latoffset"></a>`latOffset` | `real` |  |
| <a name="fld-rpc_model.lonoffset"></a>`lonOffset` | `real` |  |
| <a name="fld-rpc_model.heightoffset"></a>`heightOffset` | `real` |  |
| <a name="fld-rpc_model.linescale"></a>`lineScale` | `real` |  |
| <a name="fld-rpc_model.samplescale"></a>`sampleScale` | `real` |  |
| <a name="fld-rpc_model.latscale"></a>`latScale` | `real` |  |
| <a name="fld-rpc_model.lonscale"></a>`lonScale` | `real` |  |
| <a name="fld-rpc_model.heightscale"></a>`heightScale` | `real` |  |
| <a name="fld-rpc_model.linenumcoeff"></a>`lineNumCoeff` | `real vector` |  |
| <a name="fld-rpc_model.linedencoeff"></a>`lineDenCoeff` | `real vector` |  |
| <a name="fld-rpc_model.samplenumcoeff"></a>`sampleNumCoeff` | `real vector` |  |
| <a name="fld-rpc_model.sampledencoeff"></a>`sampleDenCoeff` | `real vector` |  |

### <a name="type-metadata"></a>`metadata`

```sml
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
```

Parsed GeoTIFF metadata summary exposed by streaming readers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metadata.width"></a>`width` | `int` |  |
| <a name="fld-metadata.height"></a>`height` | `int` |  |
| <a name="fld-metadata.bandcount"></a>`bandCount` | `int` |  |
| <a name="fld-metadata.bandtypes"></a>`bandTypes` | `GeoRaster.band_type vector` |  |
| <a name="fld-metadata.geotransform"></a>`geotransform` | `GeoRaster.geotransform` |  |
| <a name="fld-metadata.crs"></a>`crs` | `Crs.t option` |  |
| <a name="fld-metadata.rastertype"></a>`rasterType` | `raster_type` |  |
| <a name="fld-metadata.nodata"></a>`noData` | `real option` |  |
| <a name="fld-metadata.gdalmetadata"></a>`gdalMetadata` | `string option` |  |
| <a name="fld-metadata.rpc"></a>`rpc` | `rpc_model option` |  |
| <a name="fld-metadata.overviewcount"></a>`overviewCount` | `int` |  |

### <a name="type-cog_report"></a>`cog_report`

```sml
type cog_report = {
  isValid : bool,
  pageCount : int,
  isTiled : bool,
  hasOverviews : bool,
  ifdsBeforeData : bool,
  issues : string list
}
```

Structural Cloud-Optimized GeoTIFF (COG) compliance report from [`validateCog`](#val-validatecog).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cog_report.isvalid"></a>`isValid` | `bool` |  |
| <a name="fld-cog_report.pagecount"></a>`pageCount` | `int` |  |
| <a name="fld-cog_report.istiled"></a>`isTiled` | `bool` |  |
| <a name="fld-cog_report.hasoverviews"></a>`hasOverviews` | `bool` |  |
| <a name="fld-cog_report.ifdsbeforedata"></a>`ifdsBeforeData` | `bool` |  |
| <a name="fld-cog_report.issues"></a>`issues` | `string list` |  |

### <a name="type-write_options"></a>`write_options`

```sml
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
```

Configurable options for [`writeWith`](#val-writewith), [`writeCogWith`](#val-writecogwith), and [`writeCogToSink`](#val-writecogtosink).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.byteorder"></a>`byteOrder` | `Tiff.byte_order` |  |
| <a name="fld-write_options.bigtiff"></a>`bigTiff` | `bool` |  |
| <a name="fld-write_options.compression"></a>`compression` | `Tiff.compression` |  |
| <a name="fld-write_options.predictor"></a>`predictor` | `Tiff.predictor` |  |
| <a name="fld-write_options.tilewidth"></a>`tileWidth` | `int` |  |
| <a name="fld-write_options.tileheight"></a>`tileHeight` | `int` |  |
| <a name="fld-write_options.rastertype"></a>`rasterType` | `raster_type` |  |
| <a name="fld-write_options.overviewfactors"></a>`overviewFactors` | `int list` |  |
| <a name="fld-write_options.gdalmetadata"></a>`gdalMetadata` | `string option` |  |
| <a name="fld-write_options.rpc"></a>`rpc` | `rpc_model option` |  |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

O(1) random-access multi-IFD GeoTIFF/COG reader.

## Well-known TIFF/GeoTIFF tag IDs and defaults

### <a name="val-tagmodelpixelscale"></a>`tagModelPixelScale`

```sml
val tagModelPixelScale : int
```

GeoTIFF `ModelPixelScaleTag` (`33550`).

### <a name="val-tagmodeltiepoint"></a>`tagModelTiepoint`

```sml
val tagModelTiepoint : int
```

GeoTIFF `ModelTiepointTag` (`33922`).

### <a name="val-tagmodeltransformation"></a>`tagModelTransformation`

```sml
val tagModelTransformation : int
```

GeoTIFF `ModelTransformationTag` (`34264`).

### <a name="val-taggeokeydirectory"></a>`tagGeoKeyDirectory`

```sml
val tagGeoKeyDirectory : int
```

GeoTIFF `GeoKeyDirectoryTag` (`34735`).

### <a name="val-taggeodoubleparams"></a>`tagGeoDoubleParams`

```sml
val tagGeoDoubleParams : int
```

GeoTIFF `GeoDoubleParamsTag` (`34736`).

### <a name="val-taggeoasciiparams"></a>`tagGeoAsciiParams`

```sml
val tagGeoAsciiParams : int
```

GeoTIFF `GeoAsciiParamsTag` (`34737`).

### <a name="val-taggdalmetadata"></a>`tagGdalMetadata`

```sml
val tagGdalMetadata : int
```

GDAL `GDAL_METADATA` XML tag (`42112`).

### <a name="val-taggdalnodata"></a>`tagGdalNodata`

```sml
val tagGdalNodata : int
```

GDAL `GDAL_NODATA` ASCII sentinel tag (`42113`).

### <a name="val-tagrpccoefficient"></a>`tagRpcCoefficient`

```sml
val tagRpcCoefficient : int
```

GeoTIFF `RPCCoefficientTag` (`50844`).

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default tiled COG write options (LittleEndian, Deflate, 256x256 tiles, overviews `[2, 4]`).

**Example** `#tileWidth defaultWriteOptions = 256 andalso #rasterType defaultWriteOptions = PixelIsArea`

## GeoKey and CRS codecs

### <a name="val-decodegeokeys"></a>`decodeGeoKeys`

```sml
val decodeGeoKeys : Tiff.byte_order * Tiff.raw_tag list -> geokey list
```

`decodeGeoKeys (order, tags)` extracts and validates GeoKey entries from raw TIFF tags.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded` if GeoKeyDirectory or param tags are malformed.

### <a name="val-encodegeokeys"></a>`encodeGeoKeys`

```sml
val encodeGeoKeys : Tiff.byte_order * geokey list -> Tiff.raw_tag list
```

`encodeGeoKeys (order, keys)` serializes GeoKeys into tags `34735`, `34736`, and `34737`.

### <a name="val-crstogeokeys"></a>`crsToGeoKeys`

```sml
val crsToGeoKeys : Crs.t * raster_type -> geokey list
```

`crsToGeoKeys (crs, rtype)` translates a [`Crs.t`](../../gis/sig/CRS.md#type-t) and [`raster_type`](#type-raster_type) into OGC GeoTIFF 1.1 GeoKeys.

### <a name="val-geokeystocrs"></a>`geoKeysToCrs`

```sml
val geoKeysToCrs : geokey list -> Crs.t option
```

`geoKeysToCrs keys` resolves a [`Crs.t`](../../gis/sig/CRS.md#type-t) from GeoTIFF 1.1 GeoKeys when present.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` if GeoKeys define an invalid CRS.

## Full GeoTIFF / COG readers and writers

### <a name="val-read"></a>`read`

```sml
val read : Word8Vector.vector -> GeoRaster.t
```

`read bytes` decodes a GeoTIFF or COG byte vector into a [`GeoRaster.t`](../sig/GEO_RASTER.md#type-t) using [`GeoRaster.defaultLimits`](../sig/GEO_RASTER.md#val-defaultlimits).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed TIFF/GeoTIFF data or limit violations.

**Example** `let val r = GeoRaster.constant {width = 8, height = 8, bandCount = 1, bandType = GeoRaster.F32, geotransform = GeoRaster.northUpGeotransform {originX = 500000.0, originY = 4000000.0, pixelWidth = 10.0, pixelHeightAbs = 10.0}, crs = SOME (Crs.fromEpsg 32631), noData = SOME ~9999.0, value = 123.5} val r2 = read (write r) in GeoRaster.width r2 = 8 andalso Real.abs (GeoRaster.getSample (r2, 0, 3, 4) - 123.5) < 1.0e~5 end`

### <a name="val-readwithlimits"></a>`readWithLimits`

```sml
val readWithLimits : GeoRaster.limits -> Word8Vector.vector -> GeoRaster.t
```

`readWithLimits lim bytes` decodes a GeoTIFF byte vector under explicit `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `LimitExceeded` or `FormatError` on limit or parse failure.

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : string -> GeoRaster.t
```

`readFile path` reads and decodes a GeoTIFF file using [`GeoRaster.defaultLimits`](../sig/GEO_RASTER.md#val-defaultlimits).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on read or decode errors.

### <a name="val-readfilewithlimits"></a>`readFileWithLimits`

```sml
val readFileWithLimits : GeoRaster.limits -> string -> GeoRaster.t
```

`readFileWithLimits lim path` reads and decodes a GeoTIFF file under explicit `lim`.

### <a name="val-readfromsource"></a>`readFromSource`

```sml
val readFromSource : GeoRaster.limits -> ByteSource.source -> GeoRaster.t
```

`readFromSource lim src` decodes a GeoTIFF from random-access [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) `src` under `lim`.

### <a name="val-write"></a>`write`

```sml
val write : GeoRaster.t -> Word8Vector.vector
```

`write raster` encodes `raster` as a tiled GeoTIFF using [`defaultWriteOptions`](#val-defaultwriteoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if encoding fails.

### <a name="val-writewith"></a>`writeWith`

```sml
val writeWith : write_options -> GeoRaster.t -> Word8Vector.vector
```

`writeWith opts raster` encodes `raster` as a tiled GeoTIFF according to `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if options or bands are invalid.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string * GeoRaster.t -> unit
```

`writeFile (path, raster)` encodes `raster` as a tiled GeoTIFF and writes it to `path`.

### <a name="val-writecog"></a>`writeCog`

```sml
val writeCog : GeoRaster.t -> Word8Vector.vector
```

`writeCog raster` encodes `raster` as a Cloud-Optimized GeoTIFF with IFD-before-data pyramid layout.

**Example** `let val r = GeoRaster.constant {width = 32, height = 32, bandCount = 1, bandType = GeoRaster.U8, geotransform = GeoRaster.identityGeotransform, crs = SOME Crs.wgs84, noData = NONE, value = 7.0} val cog = writeCog r val rep = validateCog cog in #isValid rep andalso #ifdsBeforeData rep andalso #isTiled rep andalso #hasOverviews rep end`

### <a name="val-writecogwith"></a>`writeCogWith`

```sml
val writeCogWith : write_options -> GeoRaster.t -> Word8Vector.vector
```

`writeCogWith opts raster` encodes `raster` as a Cloud-Optimized GeoTIFF according to `opts`.

### <a name="val-writecogfile"></a>`writeCogFile`

```sml
val writeCogFile : string * GeoRaster.t -> unit
```

`writeCogFile (path, raster)` writes a Cloud-Optimized GeoTIFF to `path`.

### <a name="val-writecogtosink"></a>`writeCogToSink`

```sml
val writeCogToSink : write_options -> ByteSink.sink -> GeoRaster.t -> unit
```

`writeCogToSink opts sink raster` streams a Cloud-Optimized GeoTIFF to seekable [`ByteSink.sink`](../../io/sig/BYTE_SINK.md#type-sink) `sink`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `sink` is not seekable or options are invalid.

## COG validation

### <a name="val-validatecog"></a>`validateCog`

```sml
val validateCog : Word8Vector.vector -> cog_report
```

`validateCog bytes` inspects a GeoTIFF byte vector for COG compliance.

Verifies tiled IFDs, IFD-before-tile-data byte ordering, and descending overview resolutions.

### <a name="val-validatecogsource"></a>`validateCogSource`

```sml
val validateCogSource : ByteSource.source -> cog_report
```

`validateCogSource src` inspects `src` in O(IFDs) I/O for COG compliance.

### <a name="val-validatecogfile"></a>`validateCogFile`

```sml
val validateCogFile : string -> cog_report
```

`validateCogFile path` inspects a GeoTIFF file in O(IFDs) I/O for COG compliance.

## O(1) Windowed spatial-bbox tile reader

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : string -> reader
```

`openReader path` opens a GeoTIFF/COG file lazily without decoding pixel payloads.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed headers or limit violations.

### <a name="val-openreaderwithlimits"></a>`openReaderWithLimits`

```sml
val openReaderWithLimits : GeoRaster.limits -> string -> reader
```

`openReaderWithLimits lim path` opens a GeoTIFF/COG file lazily under `lim`.

### <a name="val-openreaderfromsource"></a>`openReaderFromSource`

```sml
val openReaderFromSource : GeoRaster.limits -> ByteSource.source -> reader
```

`openReaderFromSource lim src` opens a GeoTIFF/COG [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) lazily in O(IFDs) I/O.

### <a name="val-readermetadata"></a>`readerMetadata`

```sml
val readerMetadata : reader -> metadata
```

`readerMetadata r` returns the parsed geospatial metadata and overview count of `r`.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` releases the underlying [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) handle (idempotent).

### <a name="val-readwindowbbox"></a>`readWindowBbox`

```sml
val readWindowBbox : reader * GeoGeom.bbox -> GeoRaster.t
```

`readWindowBbox (r, bbox)` reads only the full-resolution tiles intersecting `bbox`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `bbox` does not overlap the raster extent or `r` is closed.

### <a name="val-readwindowbboxatresolution"></a>`readWindowBboxAtResolution`

```sml
val readWindowBboxAtResolution :
  reader * GeoGeom.bbox * {targetPixelWidth : real, targetPixelHeight : real} option -> GeoRaster.t
```

`readWindowBboxAtResolution (r, bbox, targetRes)` selects the matching overview and decodes only intersecting tiles.

When `targetRes` is `SOME {targetPixelWidth, targetPixelHeight}`, selects the coarsest overview at or finer than `targetRes`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `bbox` does not overlap the raster extent or `r` is closed.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readwindowbboxatresolution.targetpixelwidth"></a>`targetPixelWidth` | `real` |  |
| <a name="fld-readwindowbboxatresolution.targetpixelheight"></a>`targetPixelHeight` | `real` |  |

### <a name="val-readwindowpixels"></a>`readWindowPixels`

```sml
val readWindowPixels : reader * int * Image.rect -> GeoRaster.t
```

`readWindowPixels (r, pageIdx, rect)` reads pixel rectangle `rect` from IFD `pageIdx` via O(tiles in window) I/O.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `pageIdx` or `rect` is out of range or `r` is closed.

## PROJ GeoTIFF shift-grid loader

### <a name="val-loadshiftgrid"></a>`loadShiftGrid`

```sml
val loadShiftGrid : Word8Vector.vector -> Proj.shift_grid
```

`loadShiftGrid bytes` extracts east/north arcsecond shift bands from a GeoTIFF into [`Proj.shift_grid`](../../gis/sig/PROJ.md#type-shift_grid).

Reads band 0 (eastward shift) and band 1 (northward shift) in arcseconds unless
`GDAL_METADATA` specifies `latitude_offset`/`longitude_offset` ordering or degree units.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if the GeoTIFF has fewer than 2 bands or invalid dimensions.

### <a name="val-loadshiftgridwithlimits"></a>`loadShiftGridWithLimits`

```sml
val loadShiftGridWithLimits : GeoRaster.limits -> Word8Vector.vector -> Proj.shift_grid
```

`loadShiftGridWithLimits lim bytes` loads a PROJ shift grid from a GeoTIFF under `lim`.

### <a name="val-loadshiftgridfromsource"></a>`loadShiftGridFromSource`

```sml
val loadShiftGridFromSource : GeoRaster.limits -> ByteSource.source -> Proj.shift_grid
```

`loadShiftGridFromSource lim src` loads a PROJ shift grid from `src` under `lim`.

### <a name="val-loadshiftgridfile"></a>`loadShiftGridFile`

```sml
val loadShiftGridFile : string -> Proj.shift_grid
```

`loadShiftGridFile path` loads a PROJ shift grid from a GeoTIFF file.

## See also

[`GEO_RASTER`](../sig/GEO_RASTER.md), `CRS`, `PROJ`, `TIFF_STREAM`

---

<sub>Generated by runedoc from lib/gis/raster/geotiff\_sig.sml; do not edit.</sub>
