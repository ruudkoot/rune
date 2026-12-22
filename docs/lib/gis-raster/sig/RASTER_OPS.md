# signature RASTER_OPS

[Geospatial Raster](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **RASTER_OPS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/gis/raster/raster\_ops\_sig.sml](../../../../lib/gis/raster/raster_ops_sig.sml) |

## Synopsis

```sml
signature RASTER_OPS
structure RasterOps :> RASTER_OPS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RasterOps`](../str/RasterOps.md) | Vector-to-raster and raster-to-vector bridges, zonal statistics, point and transect sampling, band math, focal filters, and NoData interpolation (docs/plans/lib/gis.md, M14). | [lib/gis/raster/raster\_ops.sml](../../../../lib/gis/raster/raster_ops.sml) |

Vector-to-raster and raster-to-vector bridges, zonal statistics, point and
transect sampling, band math, focal filters, and NoData interpolation for
`lib/gis/raster`.

## Contents

[Types](#types) &middot;
[Vector \<-\> Raster bridges](#vector---raster-bridges) &middot;
[Zonal statistics and sampling](#zonal-statistics-and-sampling) &middot;
[Map algebra, spectral indices, focal filters, and NoData filling](#map-algebra-spectral-indices-focal-filters-and-nodata-filling)

## Interface

<pre>
signature RASTER_OPS =
sig
  type <a href="#type-zonal_stat">zonal_stat</a> = {
    <a href="#fld-zonal_stat.count">count</a> : int,
    <a href="#fld-zonal_stat.sum">sum</a> : real,
    <a href="#fld-zonal_stat.min">min</a> : real,
    <a href="#fld-zonal_stat.max">max</a> : real,
    <a href="#fld-zonal_stat.mean">mean</a> : real,
    <a href="#fld-zonal_stat.stddev">stdDev</a> : real,
    <a href="#fld-zonal_stat.median">median</a> : real,
    <a href="#fld-zonal_stat.p25">p25</a> : real,
    <a href="#fld-zonal_stat.p75">p75</a> : real
  }
  type <a href="#type-profile_sample">profile_sample</a> = {
    <a href="#fld-profile_sample.dist">dist</a> : real,
    <a href="#fld-profile_sample.coord">coord</a> : GeoGeom.coord,
    <a href="#fld-profile_sample.value">value</a> : real option
  }
  val <a href="#val-rasterize">rasterize</a> : {
    <a href="#fld-rasterize.geoms">geoms</a> : (GeoGeom.t * real) list,
    <a href="#fld-rasterize.width">width</a> : int,
    <a href="#fld-rasterize.height">height</a> : int,
    <a href="#fld-rasterize.geotransform">geotransform</a> : GeoRaster.geotransform,
    <a href="#fld-rasterize.crs">crs</a> : Crs.t option,
    <a href="#fld-rasterize.burndefault">burnDefault</a> : real,
    <a href="#fld-rasterize.nodata">noData</a> : real option,
    <a href="#fld-rasterize.alltouched">allTouched</a> : bool
  } -&gt; GeoRaster.t
  val <a href="#val-polygonize">polygonize</a> : {
    <a href="#fld-polygonize.raster">raster</a> : GeoRaster.t,
    <a href="#fld-polygonize.band">band</a> : int,
    <a href="#fld-polygonize.eightconnected">eightConnected</a> : bool,
    <a href="#fld-polygonize.masknodata">maskNoData</a> : bool
  } -&gt; (real * GeoGeom.t) list
  val <a href="#val-zonalstats">zonalStats</a> : {
    <a href="#fld-zonalstats.raster">raster</a> : GeoRaster.t,
    <a href="#fld-zonalstats.band">band</a> : int,
    <a href="#fld-zonalstats.zones">zones</a> : (int * GeoGeom.t) list
  } -&gt; (int * zonal_stat) list
  val <a href="#val-samplepoints">samplePoints</a> : {
    <a href="#fld-samplepoints.raster">raster</a> : GeoRaster.t,
    <a href="#fld-samplepoints.band">band</a> : int,
    <a href="#fld-samplepoints.pts">pts</a> : GeoGeom.coord vector,
    <a href="#fld-samplepoints.bilinear">bilinear</a> : bool
  } -&gt; real option vector
  val <a href="#val-sampleprofile">sampleProfile</a> : {
    <a href="#fld-sampleprofile.raster">raster</a> : GeoRaster.t,
    <a href="#fld-sampleprofile.band">band</a> : int,
    <a href="#fld-sampleprofile.line">line</a> : GeoGeom.t,
    <a href="#fld-sampleprofile.stepdist">stepDist</a> : real,
    <a href="#fld-sampleprofile.bilinear">bilinear</a> : bool
  } -&gt; profile_sample vector
  val <a href="#val-mapbands">mapBands</a> : {
    <a href="#fld-mapbands.rasters">rasters</a> : GeoRaster.t list,
    <a href="#fld-mapbands.bandindices">bandIndices</a> : int list,
    <a href="#fld-mapbands.outbandtype">outBandType</a> : GeoRaster.band_type,
    <a href="#fld-mapbands.nodata">noData</a> : real option,
    <a href="#fld-mapbands.f">f</a> : real vector -&gt; real
  } -&gt; GeoRaster.t
  val <a href="#val-ndvi">ndvi</a> : {
    <a href="#fld-ndvi.red">red</a> : GeoRaster.t,
    <a href="#fld-ndvi.redband">redBand</a> : int,
    <a href="#fld-ndvi.nir">nir</a> : GeoRaster.t,
    <a href="#fld-ndvi.nirband">nirBand</a> : int
  } -&gt; GeoRaster.t
  val <a href="#val-ndwi">ndwi</a> : {
    <a href="#fld-ndwi.green">green</a> : GeoRaster.t,
    <a href="#fld-ndwi.greenband">greenBand</a> : int,
    <a href="#fld-ndwi.nir">nir</a> : GeoRaster.t,
    <a href="#fld-ndwi.nirband">nirBand</a> : int
  } -&gt; GeoRaster.t
  val <a href="#val-focalkernel">focalKernel</a> : {
    <a href="#fld-focalkernel.raster">raster</a> : GeoRaster.t,
    <a href="#fld-focalkernel.band">band</a> : int,
    <a href="#fld-focalkernel.kernel">kernel</a> : real vector vector,
    <a href="#fld-focalkernel.normalize">normalize</a> : bool
  } -&gt; GeoRaster.t
  val <a href="#val-fillnodata">fillNoData</a> : {
    <a href="#fld-fillnodata.raster">raster</a> : GeoRaster.t,
    <a href="#fld-fillnodata.band">band</a> : int,
    <a href="#fld-fillnodata.maxsearchdist">maxSearchDist</a> : real,
    <a href="#fld-fillnodata.smoothingpasses">smoothingPasses</a> : int
  } -&gt; GeoRaster.t
end
</pre>

## Types

### <a name="type-zonal_stat"></a>`zonal_stat`

```sml
type zonal_stat = {
  count : int,
  sum : real,
  min : real,
  max : real,
  mean : real,
  stdDev : real,
  median : real,
  p25 : real,
  p75 : real
}
```

Descriptive statistics returned per zone by [`zonalStats`](#val-zonalstats).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-zonal_stat.count"></a>`count` | `int` |  |
| <a name="fld-zonal_stat.sum"></a>`sum` | `real` |  |
| <a name="fld-zonal_stat.min"></a>`min` | `real` |  |
| <a name="fld-zonal_stat.max"></a>`max` | `real` |  |
| <a name="fld-zonal_stat.mean"></a>`mean` | `real` |  |
| <a name="fld-zonal_stat.stddev"></a>`stdDev` | `real` |  |
| <a name="fld-zonal_stat.median"></a>`median` | `real` |  |
| <a name="fld-zonal_stat.p25"></a>`p25` | `real` |  |
| <a name="fld-zonal_stat.p75"></a>`p75` | `real` |  |

### <a name="type-profile_sample"></a>`profile_sample`

```sml
type profile_sample = {
  dist : real,
  coord : GeoGeom.coord,
  value : real option
}
```

Single sample along a linear transect returned by [`sampleProfile`](#val-sampleprofile).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-profile_sample.dist"></a>`dist` | `real` |  |
| <a name="fld-profile_sample.coord"></a>`coord` | `GeoGeom.coord` |  |
| <a name="fld-profile_sample.value"></a>`value` | `real option` |  |

## Vector \<-\> Raster bridges

### <a name="val-rasterize"></a>`rasterize`

```sml
val rasterize : {
  geoms : (GeoGeom.t * real) list,
  width : int,
  height : int,
  geotransform : GeoRaster.geotransform,
  crs : Crs.t option,
  burnDefault : real,
  noData : real option,
  allTouched : bool
} -> GeoRaster.t
```

`rasterize spec` burns vector `(geom, value)` pairs into a new `F64` raster grid.

Supports Points, LineStrings, Polygons with holes, and Multi/Collection geometries.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid dimensions, geotransform, or limit violations.

**Example** `let val gt = GeoRaster.northUpGeotransform {originX = 0.0, originY = 4.0, pixelWidth = 1.0, pixelHeightAbs = 1.0} val poly = GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (1.0, 1.0), GeoGeom.xy (3.0, 1.0), GeoGeom.xy (3.0, 3.0), GeoGeom.xy (1.0, 3.0), GeoGeom.xy (1.0, 1.0)], holes = Vector.fromList []} val r = RasterOps.rasterize {geoms = [(poly, 7.0)], width = 4, height = 4, geotransform = gt, crs = NONE, burnDefault = 0.0, noData = NONE, allTouched = false} in Real.== (GeoRaster.getSample (r, 0, 1, 1), 7.0) andalso Real.== (GeoRaster.getSample (r, 0, 0, 0), 0.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rasterize.geoms"></a>`geoms` | `(GeoGeom.t * real) list` |  |
| <a name="fld-rasterize.width"></a>`width` | `int` |  |
| <a name="fld-rasterize.height"></a>`height` | `int` |  |
| <a name="fld-rasterize.geotransform"></a>`geotransform` | `GeoRaster.geotransform` |  |
| <a name="fld-rasterize.crs"></a>`crs` | `Crs.t option` |  |
| <a name="fld-rasterize.burndefault"></a>`burnDefault` | `real` |  |
| <a name="fld-rasterize.nodata"></a>`noData` | `real option` |  |
| <a name="fld-rasterize.alltouched"></a>`allTouched` | `bool` |  |

### <a name="val-polygonize"></a>`polygonize`

```sml
val polygonize : {
  raster : GeoRaster.t,
  band : int,
  eightConnected : bool,
  maskNoData : bool
} -> (real * GeoGeom.t) list
```

`polygonize spec` extracts 4- or 8-connected equal-value regions into valid [`GeoGeom.t`](../../gis/sig/GEO_GEOM.md#type-t) polygons.

Preserves exact pixel-region topology, hole nesting, and total area.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range or geotransform is singular.

**Example** `let val r = GeoRaster.constant {width = 2, height = 2, bandCount = 1, bandType = GeoRaster.U8, geotransform = GeoRaster.identityGeotransform, crs = NONE, noData = NONE, value = 4.0} val polys = RasterOps.polygonize {raster = r, band = 0, eightConnected = false, maskNoData = true} in List.length polys = 1 andalso Real.abs (GeoTopo.area (#2 (hd polys)) - 4.0) < 1.0e~9 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polygonize.raster"></a>`raster` | `GeoRaster.t` |  |
| <a name="fld-polygonize.band"></a>`band` | `int` |  |
| <a name="fld-polygonize.eightconnected"></a>`eightConnected` | `bool` |  |
| <a name="fld-polygonize.masknodata"></a>`maskNoData` | `bool` |  |

## Zonal statistics and sampling

### <a name="val-zonalstats"></a>`zonalStats`

```sml
val zonalStats : {
  raster : GeoRaster.t,
  band : int,
  zones : (int * GeoGeom.t) list
} -> (int * zonal_stat) list
```

`zonalStats {raster, band, zones}` computes summary statistics over valid pixels inside each zone.

Empty zones return `count = 0` and zeroed summary metrics; NoData cells are ignored.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range.

**Example** `let val gt = GeoRaster.northUpGeotransform {originX = 0.0, originY = 2.0, pixelWidth = 1.0, pixelHeightAbs = 1.0} val r = GeoRaster.tabulate {width = 2, height = 2, bandCount = 1, bandType = GeoRaster.F32, geotransform = gt, crs = NONE, noData = NONE} (fn (_, x, y) => Real.fromInt (x + y * 2 + 1)) val z = GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 2.0), GeoGeom.xy (0.0, 2.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []} val res = RasterOps.zonalStats {raster = r, band = 0, zones = [(1, z)]} in case res of [(_, st)] => #count st = 4 andalso Real.abs (#mean st - 2.5) < 1.0e~6 | _ => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-zonalstats.raster"></a>`raster` | `GeoRaster.t` |  |
| <a name="fld-zonalstats.band"></a>`band` | `int` |  |
| <a name="fld-zonalstats.zones"></a>`zones` | `(int * GeoGeom.t) list` |  |

### <a name="val-samplepoints"></a>`samplePoints`

```sml
val samplePoints : {
  raster : GeoRaster.t,
  band : int,
  pts : GeoGeom.coord vector,
  bilinear : bool
} -> real option vector
```

`samplePoints {raster, band, pts, bilinear}` samples `raster` at world coordinates `pts`.

Returns `NONE` for out-of-bounds or NoData locations.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplepoints.raster"></a>`raster` | `GeoRaster.t` |  |
| <a name="fld-samplepoints.band"></a>`band` | `int` |  |
| <a name="fld-samplepoints.pts"></a>`pts` | `GeoGeom.coord vector` |  |
| <a name="fld-samplepoints.bilinear"></a>`bilinear` | `bool` |  |

### <a name="val-sampleprofile"></a>`sampleProfile`

```sml
val sampleProfile : {
  raster : GeoRaster.t,
  band : int,
  line : GeoGeom.t,
  stepDist : real,
  bilinear : bool
} -> profile_sample vector
```

`sampleProfile {raster, band, line, stepDist, bilinear}` samples along `line` at `stepDist` intervals.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range, `stepDist <= 0.0`, or `line` is not linear.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sampleprofile.raster"></a>`raster` | `GeoRaster.t` |  |
| <a name="fld-sampleprofile.band"></a>`band` | `int` |  |
| <a name="fld-sampleprofile.line"></a>`line` | `GeoGeom.t` |  |
| <a name="fld-sampleprofile.stepdist"></a>`stepDist` | `real` |  |
| <a name="fld-sampleprofile.bilinear"></a>`bilinear` | `bool` |  |

## Map algebra, spectral indices, focal filters, and NoData filling

### <a name="val-mapbands"></a>`mapBands`

```sml
val mapBands : {
  rasters : GeoRaster.t list,
  bandIndices : int list,
  outBandType : GeoRaster.band_type,
  noData : real option,
  f : real vector -> real
} -> GeoRaster.t
```

`mapBands spec` evaluates pointwise function `f` across aligned input raster bands.

Propagates NoData when any input sample at a pixel is NoData or non-finite.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on mismatched dimensions, empty input, or invalid band indices.

**Example** `let val r = GeoRaster.constant {width = 2, height = 2, bandCount = 2, bandType = GeoRaster.F32, geotransform = GeoRaster.identityGeotransform, crs = NONE, noData = NONE, value = 3.0} val m = RasterOps.mapBands {rasters = [r, r], bandIndices = [0, 1], outBandType = GeoRaster.F32, noData = NONE, f = fn v => Vector.sub (v, 0) + Vector.sub (v, 1)} in Real.== (GeoRaster.getSample (m, 0, 0, 0), 6.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mapbands.rasters"></a>`rasters` | `GeoRaster.t list` |  |
| <a name="fld-mapbands.bandindices"></a>`bandIndices` | `int list` |  |
| <a name="fld-mapbands.outbandtype"></a>`outBandType` | `GeoRaster.band_type` |  |
| <a name="fld-mapbands.nodata"></a>`noData` | `real option` |  |
| <a name="fld-mapbands.f"></a>`f` | `real vector -> real` |  |

### <a name="val-ndvi"></a>`ndvi`

```sml
val ndvi : {
  red : GeoRaster.t,
  redBand : int,
  nir : GeoRaster.t,
  nirBand : int
} -> GeoRaster.t
```

`ndvi {red, redBand, nir, nirBand}` computes `(nir - red) / (nir + red)` as an `F32` raster.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on mismatched dimensions or invalid band indices.

**Example** `let val red = GeoRaster.constant {width = 2, height = 2, bandCount = 1, bandType = GeoRaster.F32, geotransform = GeoRaster.identityGeotransform, crs = NONE, noData = NONE, value = 0.2} val nir = GeoRaster.constant {width = 2, height = 2, bandCount = 1, bandType = GeoRaster.F32, geotransform = GeoRaster.identityGeotransform, crs = NONE, noData = NONE, value = 0.6} val v = RasterOps.ndvi {red = red, redBand = 0, nir = nir, nirBand = 0} in Real.abs (GeoRaster.getSample (v, 0, 0, 0) - 0.5) < 1.0e~6 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ndvi.red"></a>`red` | `GeoRaster.t` |  |
| <a name="fld-ndvi.redband"></a>`redBand` | `int` |  |
| <a name="fld-ndvi.nir"></a>`nir` | `GeoRaster.t` |  |
| <a name="fld-ndvi.nirband"></a>`nirBand` | `int` |  |

### <a name="val-ndwi"></a>`ndwi`

```sml
val ndwi : {
  green : GeoRaster.t,
  greenBand : int,
  nir : GeoRaster.t,
  nirBand : int
} -> GeoRaster.t
```

`ndwi {green, greenBand, nir, nirBand}` computes `(green - nir) / (green + nir)` as an `F32` raster.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on mismatched dimensions or invalid band indices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ndwi.green"></a>`green` | `GeoRaster.t` |  |
| <a name="fld-ndwi.greenband"></a>`greenBand` | `int` |  |
| <a name="fld-ndwi.nir"></a>`nir` | `GeoRaster.t` |  |
| <a name="fld-ndwi.nirband"></a>`nirBand` | `int` |  |

### <a name="val-focalkernel"></a>`focalKernel`

```sml
val focalKernel : {
  raster : GeoRaster.t,
  band : int,
  kernel : real vector vector,
  normalize : bool
} -> GeoRaster.t
```

`focalKernel {raster, band, kernel, normalize}` applies a 2D convolution kernel over `band`.

Ignores NoData neighbors; when `normalize = true`, rescales by valid kernel weight sum.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range or `kernel` is empty/non-rectangular.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-focalkernel.raster"></a>`raster` | `GeoRaster.t` |  |
| <a name="fld-focalkernel.band"></a>`band` | `int` |  |
| <a name="fld-focalkernel.kernel"></a>`kernel` | `real vector vector` |  |
| <a name="fld-focalkernel.normalize"></a>`normalize` | `bool` |  |

### <a name="val-fillnodata"></a>`fillNoData`

```sml
val fillNoData : {
  raster : GeoRaster.t,
  band : int,
  maxSearchDist : real,
  smoothingPasses : int
} -> GeoRaster.t
```

`fillNoData {raster, band, maxSearchDist, smoothingPasses}` fills NoData holes by IDW interpolation.

Searches valid neighbors within `maxSearchDist` pixels and runs `smoothingPasses` 3x3 passes.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range or parameters are negative.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fillnodata.raster"></a>`raster` | `GeoRaster.t` |  |
| <a name="fld-fillnodata.band"></a>`band` | `int` |  |
| <a name="fld-fillnodata.maxsearchdist"></a>`maxSearchDist` | `real` |  |
| <a name="fld-fillnodata.smoothingpasses"></a>`smoothingPasses` | `int` |  |

## See also

[`GEO_RASTER`](../sig/GEO_RASTER.md), `GEO_GEOM`, `GEO_TOPO`, `GEO_VALID`

---

<sub>Generated by runedoc from lib/gis/raster/raster\_ops\_sig.sml; do not edit.</sub>
