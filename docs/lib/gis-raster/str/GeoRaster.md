# structure GeoRaster

[Geospatial Raster](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **GeoRaster**

|  |  |
| --- | --- |
| Signature | [`GEO_RASTER`](../sig/GEO_RASTER.md) |
| Status | required |
| Members | 56 |
| Tests | not listed |
| Source | [lib/gis/raster/geo\_raster.sml](../../../../lib/gis/raster/geo_raster.sml) |

## Synopsis

```sml
structure GeoRaster :> GEO_RASTER
```

Multi-band georeferenced raster data model, affine geotransforms,
NoData metadata, overview pyramids, and lossless Image.t bridges
(docs/plans/lib/gis.md, M13).

## Members

What each means is on [`GEO_RASTER`](../sig/GEO_RASTER.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`band_data`](../sig/GEO_RASTER.md#type-band_data) | `BandU8` &#124; `BandS8` &#124; `BandU16` &#124; `BandS16` &#124; `BandU32` &#124; `BandS32` &#124; `BandF32` &#124; `BandF64` |
| type | [`band_meta`](../sig/GEO_RASTER.md#type-band_meta) | `{name : string option, noData : real option, offset : real, scale : real, unit : string option}` |
| datatype | [`band_type`](../sig/GEO_RASTER.md#type-band_type) | `U8` &#124; `S8` &#124; `U16` &#124; `S16` &#124; `U32` &#124; `S32` &#124; `F32` &#124; `F64` |
| type | [`geotransform`](../sig/GEO_RASTER.md#type-geotransform) | `{originX : real, originY : real, pixelHeight : real, pixelWidth : real, rotX : real, rotY : real}` |
| type | [`limits`](../sig/GEO_RASTER.md#type-limits) | `{maxBands : int, maxHeight : int, maxInputBytes : int, maxPixels : int, maxTotalSamples : int, maxWidth : int}` |
| type | [`t`](../sig/GEO_RASTER.md#type-t) | *a type of its own* |
| val | [`band`](../sig/GEO_RASTER.md#val-band) | `t * int -> Tiff.band_data` |
| val | [`bandCount`](../sig/GEO_RASTER.md#val-bandcount) | `t -> int` |
| val | [`bandLength`](../sig/GEO_RASTER.md#val-bandlength) | `Tiff.band_data -> int` |
| val | [`bandMeta`](../sig/GEO_RASTER.md#val-bandmeta) | `t * int -> band_meta` |
| val | [`bandType`](../sig/GEO_RASTER.md#val-bandtype) | `Tiff.band_data -> band_type` |
| val | [`bandTypeName`](../sig/GEO_RASTER.md#val-bandtypename) | `band_type -> string` |
| val | [`bandTypes`](../sig/GEO_RASTER.md#val-bandtypes) | `t -> band_type vector` |
| val | [`bands`](../sig/GEO_RASTER.md#val-bands) | `t -> Tiff.band_data vector` |
| val | [`bounds`](../sig/GEO_RASTER.md#val-bounds) | `t -> {maxX : real, maxY : real, minX : real, minY : real}` |
| val | [`buildOverviews`](../sig/GEO_RASTER.md#val-buildoverviews) | `t * int list -> t` |
| val | [`checkDimensions`](../sig/GEO_RASTER.md#val-checkdimensions) | `limits * int * int * int -> unit` |
| val | [`constant`](../sig/GEO_RASTER.md#val-constant) | `{bandCount : int, bandType : band_type, crs : Crs.t option, geotransform : geotransform, height : int, noData : real option, value : real, width : int} -> t` |
| val | [`crs`](../sig/GEO_RASTER.md#val-crs) | `t -> Crs.t option` |
| val | [`defaultBandMeta`](../sig/GEO_RASTER.md#val-defaultbandmeta) | `band_meta` |
| val | [`defaultLimits`](../sig/GEO_RASTER.md#val-defaultlimits) | `limits` |
| val | [`fromGisLimits`](../sig/GEO_RASTER.md#val-fromgislimits) | `{maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int} -> limits` |
| val | [`fromImage`](../sig/GEO_RASTER.md#val-fromimage) | `{crs : Crs.t option, geotransform : geotransform, image : Image.t, noData : real option} -> t` |
| val | [`fromRawBands`](../sig/GEO_RASTER.md#val-fromrawbands) | `{crs : Crs.t option, geotransform : geotransform, noData : real option vector option, raw : {bands : Tiff.band_data vector, height : int, planar : bool, samplesPerPixel : int, width : int}} -> t` |
| val | [`fromTiffLimits`](../sig/GEO_RASTER.md#val-fromtifflimits) | `{maxHeight : int, maxMetadataBytes : int, maxPages : int, maxPixels : int, maxWidth : int} -> limits` |
| val | [`geotransform`](../sig/GEO_RASTER.md#val-geotransform) | `t -> geotransform` |
| val | [`getBandReals`](../sig/GEO_RASTER.md#val-getbandreals) | `t * int -> real vector` |
| val | [`getSample`](../sig/GEO_RASTER.md#val-getsample) | `t * int * int * int -> real` |
| val | [`getScaled`](../sig/GEO_RASTER.md#val-getscaled) | `t * int * int * int -> real option` |
| val | [`height`](../sig/GEO_RASTER.md#val-height) | `t -> int` |
| val | [`identityGeotransform`](../sig/GEO_RASTER.md#val-identitygeotransform) | `geotransform` |
| val | [`isNoData`](../sig/GEO_RASTER.md#val-isnodata) | `t * int * int * int -> bool` |
| val | [`isNoDataValue`](../sig/GEO_RASTER.md#val-isnodatavalue) | `real option * real -> bool` |
| val | [`make`](../sig/GEO_RASTER.md#val-make) | `{bands : Tiff.band_data vector, crs : Crs.t option, geotransform : geotransform, height : int, meta : band_meta vector option, overviews : t list, width : int} -> t` |
| val | [`makeWithLimits`](../sig/GEO_RASTER.md#val-makewithlimits) | `limits -> {bands : Tiff.band_data vector, crs : Crs.t option, geotransform : geotransform, height : int, meta : band_meta vector option, overviews : t list, width : int} -> t` |
| val | [`mapBand`](../sig/GEO_RASTER.md#val-mapband) | `int * (int * int * real -> real) -> t -> t` |
| val | [`noData`](../sig/GEO_RASTER.md#val-nodata) | `t * int -> real option` |
| val | [`northUpGeotransform`](../sig/GEO_RASTER.md#val-northupgeotransform) | `{originX : real, originY : real, pixelHeightAbs : real, pixelWidth : real} -> geotransform` |
| val | [`overviews`](../sig/GEO_RASTER.md#val-overviews) | `t -> t list` |
| val | [`pixelCenterToWorld`](../sig/GEO_RASTER.md#val-pixelcentertoworld) | `geotransform -> int * int -> real * real` |
| val | [`pixelToWorld`](../sig/GEO_RASTER.md#val-pixeltoworld) | `geotransform -> real * real -> real * real` |
| val | [`setSample`](../sig/GEO_RASTER.md#val-setsample) | `t * int * int * int * real -> t` |
| val | [`strictLimits`](../sig/GEO_RASTER.md#val-strictlimits) | `limits` |
| val | [`tabulate`](../sig/GEO_RASTER.md#val-tabulate) | `{bandCount : int, bandType : band_type, crs : Crs.t option, geotransform : geotransform, height : int, noData : real option, width : int} -> (int * int * int -> real) -> t` |
| val | [`tabulateWithLimits`](../sig/GEO_RASTER.md#val-tabulatewithlimits) | `limits -> {bandCount : int, bandType : band_type, crs : Crs.t option, geotransform : geotransform, height : int, noData : real option, width : int} -> (int * int * int -> real) -> t` |
| val | [`toImage`](../sig/GEO_RASTER.md#val-toimage) | `t -> Image.t` |
| val | [`toRawBands`](../sig/GEO_RASTER.md#val-torawbands) | `t -> {bands : Tiff.band_data vector, height : int, planar : bool, samplesPerPixel : int, width : int}` |
| val | [`toTiffLimits`](../sig/GEO_RASTER.md#val-totifflimits) | `limits -> {maxHeight : int, maxMetadataBytes : int, maxPages : int, maxPixels : int, maxWidth : int}` |
| val | [`width`](../sig/GEO_RASTER.md#val-width) | `t -> int` |
| val | [`withBandMeta`](../sig/GEO_RASTER.md#val-withbandmeta) | `int * band_meta -> t -> t` |
| val | [`withBands`](../sig/GEO_RASTER.md#val-withbands) | `Tiff.band_data vector -> t -> t` |
| val | [`withCrs`](../sig/GEO_RASTER.md#val-withcrs) | `Crs.t option -> t -> t` |
| val | [`withGeotransform`](../sig/GEO_RASTER.md#val-withgeotransform) | `geotransform -> t -> t` |
| val | [`withNoData`](../sig/GEO_RASTER.md#val-withnodata) | `int * real option -> t -> t` |
| val | [`withOverviews`](../sig/GEO_RASTER.md#val-withoverviews) | `t list -> t -> t` |
| val | [`worldToPixel`](../sig/GEO_RASTER.md#val-worldtopixel) | `geotransform -> real * real -> real * real` |

---

<sub>Generated by runedoc from lib/gis/raster/geo\_raster.sml; do not edit.</sub>
