# structure GeoTiff

[Geospatial Raster](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **GeoTiff**

|  |  |
| --- | --- |
| Signature | [`GEO_TIFF`](../sig/GEO_TIFF.md) |
| Status | required |
| Members | 49 |
| Tests | not listed |
| Source | [lib/gis/raster/geotiff.sml](../../../../lib/gis/raster/geotiff.sml) |

## Synopsis

```sml
structure GeoTiff :> GEO_TIFF
```

OGC GeoTIFF 1.1 (19-008r4) and Cloud-Optimized GeoTIFF (COG) codec,
GeoKey/CRS mapper, O(1) spatial-bbox tile reader, and PROJ shift-grid
loader (docs/plans/lib/gis.md, M13).

## Members

What each means is on [`GEO_TIFF`](../sig/GEO_TIFF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cog_report`](../sig/GEO_TIFF.md#type-cog_report) | `{hasOverviews : bool, ifdsBeforeData : bool, isTiled : bool, isValid : bool, issues : string list, pageCount : int}` |
| type | [`geokey`](../sig/GEO_TIFF.md#type-geokey) | `{keyId : int, value : geokey_value}` |
| datatype | [`geokey_value`](../sig/GEO_TIFF.md#type-geokey_value) | `GkShort` &#124; `GkDoubles` &#124; `GkAscii` |
| type | [`metadata`](../sig/GEO_TIFF.md#type-metadata) | `{bandCount : int, bandTypes : GeoRaster.band_type vector, crs : Crs.t option, gdalMetadata : string option, geotransform : {originX : real, originY : real, pixelHeight : real, pixelWidth : real, rotX : real, rotY : real}, height : int, noData : real option, overviewCount : int, rasterType : raster_type, rpc : rpc_model option, width : int}` |
| datatype | [`raster_type`](../sig/GEO_TIFF.md#type-raster_type) | `PixelIsArea` &#124; `PixelIsPoint` |
| type | [`reader`](../sig/GEO_TIFF.md#type-reader) | *a type of its own* |
| type | [`rpc_model`](../sig/GEO_TIFF.md#type-rpc_model) | `{errBias : real, errRand : real, heightOffset : real, heightScale : real, latOffset : real, latScale : real, lineDenCoeff : real vector, lineNumCoeff : real vector, lineOffset : real, lineScale : real, lonOffset : real, lonScale : real, sampleDenCoeff : real vector, sampleNumCoeff : real vector, sampleOffset : real, sampleScale : real}` |
| type | [`write_options`](../sig/GEO_TIFF.md#type-write_options) | `{bigTiff : bool, byteOrder : Binary.order, compression : Tiff.compression, gdalMetadata : string option, overviewFactors : int list, predictor : Tiff.predictor, rasterType : raster_type, rpc : rpc_model option, tileHeight : int, tileWidth : int}` |
| val | [`closeReader`](../sig/GEO_TIFF.md#val-closereader) | `reader -> unit` |
| val | [`crsToGeoKeys`](../sig/GEO_TIFF.md#val-crstogeokeys) | `Crs.t * raster_type -> geokey list` |
| val | [`decodeGeoKeys`](../sig/GEO_TIFF.md#val-decodegeokeys) | `Binary.order * {bytes : Word8Vector.vector, count : int, fieldType : int, tag : int} list -> geokey list` |
| val | [`defaultWriteOptions`](../sig/GEO_TIFF.md#val-defaultwriteoptions) | `write_options` |
| val | [`encodeGeoKeys`](../sig/GEO_TIFF.md#val-encodegeokeys) | `Binary.order * geokey list -> {bytes : Word8Vector.vector, count : int, fieldType : int, tag : int} list` |
| val | [`geoKeysToCrs`](../sig/GEO_TIFF.md#val-geokeystocrs) | `geokey list -> Crs.t option` |
| val | [`loadShiftGrid`](../sig/GEO_TIFF.md#val-loadshiftgrid) | `Word8Vector.vector -> Proj.shift_grid` |
| val | [`loadShiftGridFile`](../sig/GEO_TIFF.md#val-loadshiftgridfile) | `string -> Proj.shift_grid` |
| val | [`loadShiftGridFromSource`](../sig/GEO_TIFF.md#val-loadshiftgridfromsource) | `{maxBands : int, maxHeight : int, maxInputBytes : int, maxPixels : int, maxTotalSamples : int, maxWidth : int} -> ByteSource.source -> Proj.shift_grid` |
| val | [`loadShiftGridWithLimits`](../sig/GEO_TIFF.md#val-loadshiftgridwithlimits) | `{maxBands : int, maxHeight : int, maxInputBytes : int, maxPixels : int, maxTotalSamples : int, maxWidth : int} -> Word8Vector.vector -> Proj.shift_grid` |
| val | [`openReader`](../sig/GEO_TIFF.md#val-openreader) | `string -> reader` |
| val | [`openReaderFromSource`](../sig/GEO_TIFF.md#val-openreaderfromsource) | `{maxBands : int, maxHeight : int, maxInputBytes : int, maxPixels : int, maxTotalSamples : int, maxWidth : int} -> ByteSource.source -> reader` |
| val | [`openReaderWithLimits`](../sig/GEO_TIFF.md#val-openreaderwithlimits) | `{maxBands : int, maxHeight : int, maxInputBytes : int, maxPixels : int, maxTotalSamples : int, maxWidth : int} -> string -> reader` |
| val | [`read`](../sig/GEO_TIFF.md#val-read) | `Word8Vector.vector -> GeoRaster.t` |
| val | [`readFile`](../sig/GEO_TIFF.md#val-readfile) | `string -> GeoRaster.t` |
| val | [`readFileWithLimits`](../sig/GEO_TIFF.md#val-readfilewithlimits) | `{maxBands : int, maxHeight : int, maxInputBytes : int, maxPixels : int, maxTotalSamples : int, maxWidth : int} -> string -> GeoRaster.t` |
| val | [`readFromSource`](../sig/GEO_TIFF.md#val-readfromsource) | `{maxBands : int, maxHeight : int, maxInputBytes : int, maxPixels : int, maxTotalSamples : int, maxWidth : int} -> ByteSource.source -> GeoRaster.t` |
| val | [`readWindowBbox`](../sig/GEO_TIFF.md#val-readwindowbbox) | `reader * {maxX : real, maxY : real, minX : real, minY : real} -> GeoRaster.t` |
| val | [`readWindowBboxAtResolution`](../sig/GEO_TIFF.md#val-readwindowbboxatresolution) | `reader * {maxX : real, maxY : real, minX : real, minY : real} * {targetPixelHeight : real, targetPixelWidth : real} option -> GeoRaster.t` |
| val | [`readWindowPixels`](../sig/GEO_TIFF.md#val-readwindowpixels) | `reader * int * {height : int, width : int, x : int, y : int} -> GeoRaster.t` |
| val | [`readWithLimits`](../sig/GEO_TIFF.md#val-readwithlimits) | `{maxBands : int, maxHeight : int, maxInputBytes : int, maxPixels : int, maxTotalSamples : int, maxWidth : int} -> Word8Vector.vector -> GeoRaster.t` |
| val | [`readerMetadata`](../sig/GEO_TIFF.md#val-readermetadata) | `reader -> metadata` |
| val | [`tagGdalMetadata`](../sig/GEO_TIFF.md#val-taggdalmetadata) | `int` |
| val | [`tagGdalNodata`](../sig/GEO_TIFF.md#val-taggdalnodata) | `int` |
| val | [`tagGeoAsciiParams`](../sig/GEO_TIFF.md#val-taggeoasciiparams) | `int` |
| val | [`tagGeoDoubleParams`](../sig/GEO_TIFF.md#val-taggeodoubleparams) | `int` |
| val | [`tagGeoKeyDirectory`](../sig/GEO_TIFF.md#val-taggeokeydirectory) | `int` |
| val | [`tagModelPixelScale`](../sig/GEO_TIFF.md#val-tagmodelpixelscale) | `int` |
| val | [`tagModelTiepoint`](../sig/GEO_TIFF.md#val-tagmodeltiepoint) | `int` |
| val | [`tagModelTransformation`](../sig/GEO_TIFF.md#val-tagmodeltransformation) | `int` |
| val | [`tagRpcCoefficient`](../sig/GEO_TIFF.md#val-tagrpccoefficient) | `int` |
| val | [`validateCog`](../sig/GEO_TIFF.md#val-validatecog) | `Word8Vector.vector -> cog_report` |
| val | [`validateCogFile`](../sig/GEO_TIFF.md#val-validatecogfile) | `string -> cog_report` |
| val | [`validateCogSource`](../sig/GEO_TIFF.md#val-validatecogsource) | `ByteSource.source -> cog_report` |
| val | [`write`](../sig/GEO_TIFF.md#val-write) | `GeoRaster.t -> Word8Vector.vector` |
| val | [`writeCog`](../sig/GEO_TIFF.md#val-writecog) | `GeoRaster.t -> Word8Vector.vector` |
| val | [`writeCogFile`](../sig/GEO_TIFF.md#val-writecogfile) | `string * GeoRaster.t -> unit` |
| val | [`writeCogToSink`](../sig/GEO_TIFF.md#val-writecogtosink) | `write_options -> ByteSink.sink -> GeoRaster.t -> unit` |
| val | [`writeCogWith`](../sig/GEO_TIFF.md#val-writecogwith) | `write_options -> GeoRaster.t -> Word8Vector.vector` |
| val | [`writeFile`](../sig/GEO_TIFF.md#val-writefile) | `string * GeoRaster.t -> unit` |
| val | [`writeWith`](../sig/GEO_TIFF.md#val-writewith) | `write_options -> GeoRaster.t -> Word8Vector.vector` |

---

<sub>Generated by runedoc from lib/gis/raster/geotiff.sml; do not edit.</sub>
