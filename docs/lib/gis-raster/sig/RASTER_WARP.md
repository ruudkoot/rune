# signature RASTER_WARP

[Geospatial Raster](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **RASTER_WARP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/gis/raster/raster\_warp\_sig.sml](../../../../lib/gis/raster/raster_warp_sig.sml) |

## Synopsis

```sml
signature RASTER_WARP
structure RasterWarp :> RASTER_WARP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RasterWarp`](../str/RasterWarp.md) | Raster reprojection, resampling, cropping, mosaicking, and overview pyramid generation (docs/plans/lib/gis.md, M14). | [lib/gis/raster/raster\_warp.sml](../../../../lib/gis/raster/raster_warp.sml) |

Raster reprojection, resampling, cropping, mosaicking, and overview
pyramid generation for `lib/gis/raster`.

## Contents

[Types](#types) &middot;
[Reprojection and grid warping](#reprojection-and-grid-warping) &middot;
[Cropping, masking, mosaicking, and overviews](#cropping-masking-mosaicking-and-overviews)

## Interface

<pre>
signature RASTER_WARP =
sig
  datatype <a href="#type-resample">resample</a> =
      <a href="#con-nearest">Nearest</a>
    | <a href="#con-bilinear">Bilinear</a>
    | <a href="#con-bicubic">Bicubic</a>
    | <a href="#con-lanczos3">Lanczos3</a>
    | <a href="#con-average">Average</a>
    | <a href="#con-mode">Mode</a>
    | <a href="#con-min">Min</a>
    | <a href="#con-max">Max</a>
  type <a href="#type-target_grid">target_grid</a> = {
    <a href="#fld-target_grid.width">width</a> : int,
    <a href="#fld-target_grid.height">height</a> : int,
    <a href="#fld-target_grid.geotransform">geotransform</a> : GeoRaster.geotransform,
    <a href="#fld-target_grid.crs">crs</a> : Crs.t option
  }
  val <a href="#val-warptogrid">warpToGrid</a> : {
    <a href="#fld-warptogrid.src">src</a> : GeoRaster.t,
    <a href="#fld-warptogrid.dstgrid">dstGrid</a> : target_grid,
    <a href="#fld-warptogrid.resample">resample</a> : resample,
    <a href="#fld-warptogrid.dstbandtype">dstBandType</a> : GeoRaster.band_type option,
    <a href="#fld-warptogrid.dstnodata">dstNoData</a> : real option,
    <a href="#fld-warptogrid.gridprovider">gridProvider</a> : Proj.grid_provider option
  } -&gt; GeoRaster.t
  val <a href="#val-warptogridwithlimits">warpToGridWithLimits</a> : GeoRaster.limits -&gt; {
    <a href="#fld-warptogridwithlimits.src">src</a> : GeoRaster.t,
    <a href="#fld-warptogridwithlimits.dstgrid">dstGrid</a> : target_grid,
    <a href="#fld-warptogridwithlimits.resample">resample</a> : resample,
    <a href="#fld-warptogridwithlimits.dstbandtype">dstBandType</a> : GeoRaster.band_type option,
    <a href="#fld-warptogridwithlimits.dstnodata">dstNoData</a> : real option,
    <a href="#fld-warptogridwithlimits.gridprovider">gridProvider</a> : Proj.grid_provider option
  } -&gt; GeoRaster.t
  val <a href="#val-warptocrs">warpToCrs</a> : {
    <a href="#fld-warptocrs.src">src</a> : GeoRaster.t,
    <a href="#fld-warptocrs.dstcrs">dstCrs</a> : Crs.t,
    <a href="#fld-warptocrs.targetres">targetRes</a> : (real * real) option,
    <a href="#fld-warptocrs.resample">resample</a> : resample,
    <a href="#fld-warptocrs.dstbandtype">dstBandType</a> : GeoRaster.band_type option,
    <a href="#fld-warptocrs.gridprovider">gridProvider</a> : Proj.grid_provider option
  } -&gt; GeoRaster.t
  val <a href="#val-crop">crop</a> : {
    <a href="#fld-crop.src">src</a> : GeoRaster.t,
    <a href="#fld-crop.bbox">bbox</a> : GeoGeom.bbox
  } -&gt; GeoRaster.t
  val <a href="#val-croptogeom">cropToGeom</a> : {
    <a href="#fld-croptogeom.src">src</a> : GeoRaster.t,
    <a href="#fld-croptogeom.geom">geom</a> : GeoGeom.t,
    <a href="#fld-croptogeom.maskoutside">maskOutside</a> : bool
  } -&gt; GeoRaster.t
  val <a href="#val-maskbygeom">maskByGeom</a> : {
    <a href="#fld-maskbygeom.src">src</a> : GeoRaster.t,
    <a href="#fld-maskbygeom.geom">geom</a> : GeoGeom.t,
    <a href="#fld-maskbygeom.invert">invert</a> : bool,
    <a href="#fld-maskbygeom.nodata">noData</a> : real option
  } -&gt; GeoRaster.t
  val <a href="#val-mosaic">mosaic</a> : {
    <a href="#fld-mosaic.rasters">rasters</a> : GeoRaster.t list,
    <a href="#fld-mosaic.resample">resample</a> : resample,
    <a href="#fld-mosaic.crs">crs</a> : Crs.t option
  } -&gt; GeoRaster.t
  val <a href="#val-buildoverviews">buildOverviews</a> : {
    <a href="#fld-buildoverviews.src">src</a> : GeoRaster.t,
    <a href="#fld-buildoverviews.factors">factors</a> : int list,
    <a href="#fld-buildoverviews.resample">resample</a> : resample
  } -&gt; GeoRaster.t
end
</pre>

## Types

### <a name="type-resample"></a>`resample`

```sml
datatype resample =
    Nearest
  | Bilinear
  | Bicubic
  | Lanczos3
  | Average
  | Mode
  | Min
  | Max
```

Pixel resampling and aggregation kernel.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nearest"></a>`Nearest` |  | Nearest-neighbor point sampling. |
| <a name="con-bilinear"></a>`Bilinear` |  | 2x2 bilinear interpolation. |
| <a name="con-bicubic"></a>`Bicubic` |  | 4x4 Catmull-Rom bicubic interpolation. |
| <a name="con-lanczos3"></a>`Lanczos3` |  | 6x6 windowed sinc Lanczos (a = 3) interpolation. |
| <a name="con-average"></a>`Average` |  | Mean of valid source samples in cell footprint. |
| <a name="con-mode"></a>`Mode` |  | Most frequent rounded value in cell footprint. |
| <a name="con-min"></a>`Min` |  | Minimum valid source sample in cell footprint. |
| <a name="con-max"></a>`Max` |  | Maximum valid source sample in cell footprint. |

### <a name="type-target_grid"></a>`target_grid`

```sml
type target_grid = {
  width : int,
  height : int,
  geotransform : GeoRaster.geotransform,
  crs : Crs.t option
}
```

Target grid geometry specification for [`warpToGrid`](#val-warptogrid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-target_grid.width"></a>`width` | `int` |  |
| <a name="fld-target_grid.height"></a>`height` | `int` |  |
| <a name="fld-target_grid.geotransform"></a>`geotransform` | `GeoRaster.geotransform` |  |
| <a name="fld-target_grid.crs"></a>`crs` | `Crs.t option` |  |

## Reprojection and grid warping

### <a name="val-warptogrid"></a>`warpToGrid`

```sml
val warpToGrid : {
  src : GeoRaster.t,
  dstGrid : target_grid,
  resample : resample,
  dstBandType : GeoRaster.band_type option,
  dstNoData : real option,
  gridProvider : Proj.grid_provider option
} -> GeoRaster.t
```

`warpToGrid spec` resamples `src` onto `dstGrid` using inverse CRS projection.

Propagates NoData across out-of-bounds areas and respects `dstBandType` and `dstNoData`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid dimensions, projection failure, or limit violations.

**Example** `let val r = GeoRaster.constant {width = 4, height = 4, bandCount = 1, bandType = GeoRaster.F32, geotransform = GeoRaster.identityGeotransform, crs = SOME Crs.wgs84, noData = NONE, value = 5.0} val w = RasterWarp.warpToGrid {src = r, dstGrid = {width = 2, height = 2, geotransform = GeoRaster.identityGeotransform, crs = SOME Crs.wgs84}, resample = RasterWarp.Bilinear, dstBandType = NONE, dstNoData = NONE, gridProvider = NONE} in GeoRaster.width w = 2 andalso Real.abs (GeoRaster.getSample (w, 0, 0, 0) - 5.0) < 1.0e~6 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-warptogrid.src"></a>`src` | `GeoRaster.t` |  |
| <a name="fld-warptogrid.dstgrid"></a>`dstGrid` | `target_grid` |  |
| <a name="fld-warptogrid.resample"></a>`resample` | `resample` |  |
| <a name="fld-warptogrid.dstbandtype"></a>`dstBandType` | `GeoRaster.band_type option` |  |
| <a name="fld-warptogrid.dstnodata"></a>`dstNoData` | `real option` |  |
| <a name="fld-warptogrid.gridprovider"></a>`gridProvider` | `Proj.grid_provider option` |  |

### <a name="val-warptogridwithlimits"></a>`warpToGridWithLimits`

```sml
val warpToGridWithLimits : GeoRaster.limits -> {
  src : GeoRaster.t,
  dstGrid : target_grid,
  resample : resample,
  dstBandType : GeoRaster.band_type option,
  dstNoData : real option,
  gridProvider : Proj.grid_provider option
} -> GeoRaster.t
```

`warpToGridWithLimits lim spec` resamples `src` onto `dstGrid` under explicit `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `LimitExceeded` or `ProjectionDomain` on failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-warptogridwithlimits.src"></a>`src` | `GeoRaster.t` |  |
| <a name="fld-warptogridwithlimits.dstgrid"></a>`dstGrid` | `target_grid` |  |
| <a name="fld-warptogridwithlimits.resample"></a>`resample` | `resample` |  |
| <a name="fld-warptogridwithlimits.dstbandtype"></a>`dstBandType` | `GeoRaster.band_type option` |  |
| <a name="fld-warptogridwithlimits.dstnodata"></a>`dstNoData` | `real option` |  |
| <a name="fld-warptogridwithlimits.gridprovider"></a>`gridProvider` | `Proj.grid_provider option` |  |

### <a name="val-warptocrs"></a>`warpToCrs`

```sml
val warpToCrs : {
  src : GeoRaster.t,
  dstCrs : Crs.t,
  targetRes : (real * real) option,
  resample : resample,
  dstBandType : GeoRaster.band_type option,
  gridProvider : Proj.grid_provider option
} -> GeoRaster.t
```

`warpToCrs spec` reprojects `src` into `dstCrs`, computing bounds and resolution automatically.

When `targetRes` is `NONE`, estimates output pixel spacing from projected source bounds.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on missing source CRS, projection failure, or limit violations.

**Example** `let val gt = GeoRaster.northUpGeotransform {originX = 0.0, originY = 2.0, pixelWidth = 0.5, pixelHeightAbs = 0.5} val r = GeoRaster.constant {width = 4, height = 4, bandCount = 1, bandType = GeoRaster.F32, geotransform = gt, crs = SOME Crs.wgs84, noData = SOME ~9999.0, value = 10.0} val w = RasterWarp.warpToCrs {src = r, dstCrs = Crs.webMercator, targetRes = NONE, resample = RasterWarp.Nearest, dstBandType = NONE, gridProvider = NONE} in GeoRaster.width w > 0 andalso GeoRaster.height w > 0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-warptocrs.src"></a>`src` | `GeoRaster.t` |  |
| <a name="fld-warptocrs.dstcrs"></a>`dstCrs` | `Crs.t` |  |
| <a name="fld-warptocrs.targetres"></a>`targetRes` | `(real * real) option` |  |
| <a name="fld-warptocrs.resample"></a>`resample` | `resample` |  |
| <a name="fld-warptocrs.dstbandtype"></a>`dstBandType` | `GeoRaster.band_type option` |  |
| <a name="fld-warptocrs.gridprovider"></a>`gridProvider` | `Proj.grid_provider option` |  |

## Cropping, masking, mosaicking, and overviews

### <a name="val-crop"></a>`crop`

```sml
val crop : {
  src : GeoRaster.t,
  bbox : GeoGeom.bbox
} -> GeoRaster.t
```

`crop {src, bbox}` clips `src` to the pixel window intersecting `bbox`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `bbox` is invalid or disjoint from `src`.

**Example** `let val gt = GeoRaster.northUpGeotransform {originX = 0.0, originY = 10.0, pixelWidth = 1.0, pixelHeightAbs = 1.0} val r = GeoRaster.constant {width = 10, height = 10, bandCount = 1, bandType = GeoRaster.U8, geotransform = gt, crs = NONE, noData = NONE, value = 3.0} val c = RasterWarp.crop {src = r, bbox = {minX = 2.0, minY = 3.0, maxX = 6.0, maxY = 8.0}} in GeoRaster.width c = 4 andalso GeoRaster.height c = 5 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crop.src"></a>`src` | `GeoRaster.t` |  |
| <a name="fld-crop.bbox"></a>`bbox` | `GeoGeom.bbox` |  |

### <a name="val-croptogeom"></a>`cropToGeom`

```sml
val cropToGeom : {
  src : GeoRaster.t,
  geom : GeoGeom.t,
  maskOutside : bool
} -> GeoRaster.t
```

`cropToGeom {src, geom, maskOutside}` clips `src` to `geom`'s envelope and optionally masks exterior pixels.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `geom` is empty or disjoint from `src`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-croptogeom.src"></a>`src` | `GeoRaster.t` |  |
| <a name="fld-croptogeom.geom"></a>`geom` | `GeoGeom.t` |  |
| <a name="fld-croptogeom.maskoutside"></a>`maskOutside` | `bool` |  |

### <a name="val-maskbygeom"></a>`maskByGeom`

```sml
val maskByGeom : {
  src : GeoRaster.t,
  geom : GeoGeom.t,
  invert : bool,
  noData : real option
} -> GeoRaster.t
```

`maskByGeom {src, geom, invert, noData}` masks pixels outside (or inside if `invert`) `geom` to NoData.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `geom` is empty.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-maskbygeom.src"></a>`src` | `GeoRaster.t` |  |
| <a name="fld-maskbygeom.geom"></a>`geom` | `GeoGeom.t` |  |
| <a name="fld-maskbygeom.invert"></a>`invert` | `bool` |  |
| <a name="fld-maskbygeom.nodata"></a>`noData` | `real option` |  |

### <a name="val-mosaic"></a>`mosaic`

```sml
val mosaic : {
  rasters : GeoRaster.t list,
  resample : resample,
  crs : Crs.t option
} -> GeoRaster.t
```

`mosaic {rasters, resample, crs}` composites multiple rasters onto a unified grid.

Valid pixels from later rasters overwrite earlier ones; NoData gaps fall through.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `rasters` is empty, band counts differ, or bounds exceed limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mosaic.rasters"></a>`rasters` | `GeoRaster.t list` |  |
| <a name="fld-mosaic.resample"></a>`resample` | `resample` |  |
| <a name="fld-mosaic.crs"></a>`crs` | `Crs.t option` |  |

### <a name="val-buildoverviews"></a>`buildOverviews`

```sml
val buildOverviews : {
  src : GeoRaster.t,
  factors : int list,
  resample : resample
} -> GeoRaster.t
```

`buildOverviews {src, factors, resample}` generates reduced-resolution overview layers for `src`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if any factor is `< 2`.

**Example** `let val r = GeoRaster.constant {width = 8, height = 8, bandCount = 1, bandType = GeoRaster.U8, geotransform = GeoRaster.identityGeotransform, crs = NONE, noData = NONE, value = 9.0} val r2 = RasterWarp.buildOverviews {src = r, factors = [2, 4], resample = RasterWarp.Average} in List.length (GeoRaster.overviews r2) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildoverviews.src"></a>`src` | `GeoRaster.t` |  |
| <a name="fld-buildoverviews.factors"></a>`factors` | `int list` |  |
| <a name="fld-buildoverviews.resample"></a>`resample` | `resample` |  |

## See also

[`GEO_RASTER`](../sig/GEO_RASTER.md), [`GEO_TIFF`](../sig/GEO_TIFF.md), `PROJ`, `CRS`

---

<sub>Generated by runedoc from lib/gis/raster/raster\_warp\_sig.sml; do not edit.</sub>
