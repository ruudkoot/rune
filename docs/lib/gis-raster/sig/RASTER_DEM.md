# signature RASTER_DEM

[Geospatial Raster](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **RASTER_DEM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/gis/raster/raster\_dem\_sig.sml](../../../../lib/gis/raster/raster_dem_sig.sml) |

## Synopsis

```sml
signature RASTER_DEM
structure RasterDem :> RASTER_DEM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RasterDem`](../str/RasterDem.md) | Digital Elevation Model (DEM) terrain derivatives, Marching Squares elevation contours and filled contour bands, line-of-sight viewshed, and D8 hydrological modeling (docs/plans/lib/gis.md, M14). | [lib/gis/raster/raster\_dem.sml](../../../../lib/gis/raster/raster_dem.sml) |

Digital Elevation Model (DEM) terrain derivatives, Marching Squares
elevation contours and filled contour bands, line-of-sight viewshed, and
D8 hydrological modeling for `lib/gis/raster`.

## Contents

[Types](#types) &middot;
[Terrain morphometry](#terrain-morphometry) &middot;
[Elevation contours and viewshed](#elevation-contours-and-viewshed) &middot;
[D8 hydrological analysis](#d8-hydrological-analysis)

## Interface

<pre>
signature RASTER_DEM =
sig
  datatype <a href="#type-slope_method">slope_method</a> =
      <a href="#con-horn">Horn</a>
    | <a href="#con-zevenbergenthorne">ZevenbergenThorne</a>
  datatype <a href="#type-slope_unit">slope_unit</a> =
      <a href="#con-degrees">Degrees</a>
    | <a href="#con-radians">Radians</a>
    | <a href="#con-percent">Percent</a>
  type <a href="#type-contour_band">contour_band</a> = {
    <a href="#fld-contour_band.low">low</a> : real,
    <a href="#fld-contour_band.high">high</a> : real,
    <a href="#fld-contour_band.geom">geom</a> : GeoGeom.t
  }
  val <a href="#val-slope">slope</a> : {
    <a href="#fld-slope.dem">dem</a> : GeoRaster.t,
    <a href="#fld-slope.band">band</a> : int,
    <a href="#fld-slope.method">method</a> : slope_method,
    <a href="#fld-slope.unit">unit</a> : slope_unit,
    <a href="#fld-slope.zfactor">zFactor</a> : real
  } -&gt; GeoRaster.t
  val <a href="#val-aspect">aspect</a> : {
    <a href="#fld-aspect.dem">dem</a> : GeoRaster.t,
    <a href="#fld-aspect.band">band</a> : int,
    <a href="#fld-aspect.method">method</a> : slope_method,
    <a href="#fld-aspect.zfactor">zFactor</a> : real
  } -&gt; GeoRaster.t
  val <a href="#val-hillshade">hillshade</a> : {
    <a href="#fld-hillshade.dem">dem</a> : GeoRaster.t,
    <a href="#fld-hillshade.band">band</a> : int,
    <a href="#fld-hillshade.azimuthdeg">azimuthDeg</a> : real,
    <a href="#fld-hillshade.altitudedeg">altitudeDeg</a> : real,
    <a href="#fld-hillshade.zfactor">zFactor</a> : real,
    <a href="#fld-hillshade.scale">scale</a> : real
  } -&gt; GeoRaster.t
  val <a href="#val-hillshademulti">hillshadeMulti</a> : {
    <a href="#fld-hillshademulti.dem">dem</a> : GeoRaster.t,
    <a href="#fld-hillshademulti.band">band</a> : int,
    <a href="#fld-hillshademulti.altitudedeg">altitudeDeg</a> : real,
    <a href="#fld-hillshademulti.zfactor">zFactor</a> : real,
    <a href="#fld-hillshademulti.scale">scale</a> : real
  } -&gt; GeoRaster.t
  val <a href="#val-tri">tri</a> : {
    <a href="#fld-tri.dem">dem</a> : GeoRaster.t,
    <a href="#fld-tri.band">band</a> : int
  } -&gt; GeoRaster.t
  val <a href="#val-tpi">tpi</a> : {
    <a href="#fld-tpi.dem">dem</a> : GeoRaster.t,
    <a href="#fld-tpi.band">band</a> : int
  } -&gt; GeoRaster.t
  val <a href="#val-roughness">roughness</a> : {
    <a href="#fld-roughness.dem">dem</a> : GeoRaster.t,
    <a href="#fld-roughness.band">band</a> : int
  } -&gt; GeoRaster.t
  val <a href="#val-contours">contours</a> : {
    <a href="#fld-contours.dem">dem</a> : GeoRaster.t,
    <a href="#fld-contours.band">band</a> : int,
    <a href="#fld-contours.interval">interval</a> : real,
    <a href="#fld-contours.base">base</a> : real
  } -&gt; (real * GeoGeom.t) list
  val <a href="#val-contourbands">contourBands</a> : {
    <a href="#fld-contourbands.dem">dem</a> : GeoRaster.t,
    <a href="#fld-contourbands.band">band</a> : int,
    <a href="#fld-contourbands.levels">levels</a> : real vector
  } -&gt; contour_band list
  val <a href="#val-viewshed">viewshed</a> : {
    <a href="#fld-viewshed.dem">dem</a> : GeoRaster.t,
    <a href="#fld-viewshed.band">band</a> : int,
    <a href="#fld-viewshed.observerx">observerX</a> : real,
    <a href="#fld-viewshed.observery">observerY</a> : real,
    <a href="#fld-viewshed.observerheight">observerHeight</a> : real,
    <a href="#fld-viewshed.targetheight">targetHeight</a> : real,
    <a href="#fld-viewshed.maxradius">maxRadius</a> : real option,
    <a href="#fld-viewshed.earthcurvature">earthCurvature</a> : bool,
    <a href="#fld-viewshed.refractioncoeff">refractionCoeff</a> : real
  } -&gt; GeoRaster.t
  val <a href="#val-fillsinks">fillSinks</a> : {
    <a href="#fld-fillsinks.dem">dem</a> : GeoRaster.t,
    <a href="#fld-fillsinks.band">band</a> : int
  } -&gt; GeoRaster.t
  val <a href="#val-flowdirection">flowDirection</a> : {
    <a href="#fld-flowdirection.dem">dem</a> : GeoRaster.t,
    <a href="#fld-flowdirection.band">band</a> : int
  } -&gt; GeoRaster.t
  val <a href="#val-flowaccumulation">flowAccumulation</a> : {
    <a href="#fld-flowaccumulation.flowdir">flowDir</a> : GeoRaster.t
  } -&gt; GeoRaster.t
  val <a href="#val-extractstreams">extractStreams</a> : {
    <a href="#fld-extractstreams.flowaccum">flowAccum</a> : GeoRaster.t,
    <a href="#fld-extractstreams.flowdir">flowDir</a> : GeoRaster.t,
    <a href="#fld-extractstreams.threshold">threshold</a> : real
  } -&gt; GeoGeom.t
  val <a href="#val-watersheds">watersheds</a> : {
    <a href="#fld-watersheds.flowdir">flowDir</a> : GeoRaster.t,
    <a href="#fld-watersheds.pourpoints">pourPoints</a> : (int * GeoGeom.coord) list
  } -&gt; GeoRaster.t
end
</pre>

## Types

### <a name="type-slope_method"></a>`slope_method`

```sml
datatype slope_method =
    Horn
  | ZevenbergenThorne
```

Finite-difference gradient method for slope and aspect.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-horn"></a>`Horn` |  | 3x3 weighted Horn (1981) gradient operator. |
| <a name="con-zevenbergenthorne"></a>`ZevenbergenThorne` |  | 4-neighbor Zevenbergen &amp; Thorne (1987) gradient operator. |

### <a name="type-slope_unit"></a>`slope_unit`

```sml
datatype slope_unit =
    Degrees
  | Radians
  | Percent
```

Output angular or rise/run unit for [`slope`](#val-slope).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-degrees"></a>`Degrees` |  | Slope angle in degrees `[0, 90)`. |
| <a name="con-radians"></a>`Radians` |  | Slope angle in radians `[0, pi/2)`. |
| <a name="con-percent"></a>`Percent` |  | Rise over run multiplied by `100.0`. |

### <a name="type-contour_band"></a>`contour_band`

```sml
type contour_band = {
  low : real,
  high : real,
  geom : GeoGeom.t
}
```

A filled elevation contour band `[low, high]` and its polygon geometry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-contour_band.low"></a>`low` | `real` |  |
| <a name="fld-contour_band.high"></a>`high` | `real` |  |
| <a name="fld-contour_band.geom"></a>`geom` | `GeoGeom.t` |  |

## Terrain morphometry

### <a name="val-slope"></a>`slope`

```sml
val slope : {
  dem : GeoRaster.t,
  band : int,
  method : slope_method,
  unit : slope_unit,
  zFactor : real
} -> GeoRaster.t
```

`slope {dem, band, method, unit, zFactor}` computes terrain slope from elevation `band`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range or `zFactor <= 0.0`.

**Example** `let val gt = GeoRaster.northUpGeotransform {originX = 0.0, originY = 3.0, pixelWidth = 10.0, pixelHeightAbs = 10.0} val dem = GeoRaster.tabulate {width = 3, height = 3, bandCount = 1, bandType = GeoRaster.F32, geotransform = gt, crs = NONE, noData = NONE} (fn (_, x, _) => Real.fromInt x * 10.0) val s = RasterDem.slope {dem = dem, band = 0, method = RasterDem.Horn, unit = RasterDem.Degrees, zFactor = 1.0} in Real.abs (GeoRaster.getSample (s, 0, 1, 1) - 45.0) < 1.0e~4 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slope.dem"></a>`dem` | `GeoRaster.t` |  |
| <a name="fld-slope.band"></a>`band` | `int` |  |
| <a name="fld-slope.method"></a>`method` | `slope_method` |  |
| <a name="fld-slope.unit"></a>`unit` | `slope_unit` |  |
| <a name="fld-slope.zfactor"></a>`zFactor` | `real` |  |

### <a name="val-aspect"></a>`aspect`

```sml
val aspect : {
  dem : GeoRaster.t,
  band : int,
  method : slope_method,
  zFactor : real
} -> GeoRaster.t
```

`aspect {dem, band, method, zFactor}` computes steepest-descent azimuth in degrees `[0, 360)`.

Returns `~1.0` for flat cells and preserves NoData cells.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range or `zFactor <= 0.0`.

**Example** `let val gt = GeoRaster.northUpGeotransform {originX = 0.0, originY = 3.0, pixelWidth = 10.0, pixelHeightAbs = 10.0} val dem = GeoRaster.tabulate {width = 3, height = 3, bandCount = 1, bandType = GeoRaster.F32, geotransform = gt, crs = NONE, noData = NONE} (fn (_, x, _) => Real.fromInt (2 - x) * 10.0) val a = RasterDem.aspect {dem = dem, band = 0, method = RasterDem.Horn, zFactor = 1.0} in Real.abs (GeoRaster.getSample (a, 0, 1, 1) - 90.0) < 1.0e~4 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aspect.dem"></a>`dem` | `GeoRaster.t` |  |
| <a name="fld-aspect.band"></a>`band` | `int` |  |
| <a name="fld-aspect.method"></a>`method` | `slope_method` |  |
| <a name="fld-aspect.zfactor"></a>`zFactor` | `real` |  |

### <a name="val-hillshade"></a>`hillshade`

```sml
val hillshade : {
  dem : GeoRaster.t,
  band : int,
  azimuthDeg : real,
  altitudeDeg : real,
  zFactor : real,
  scale : real
} -> GeoRaster.t
```

`hillshade spec` computes single-light-source shaded relief in `[0.0, 255.0]`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range or `zFactor`/`scale` are non-positive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hillshade.dem"></a>`dem` | `GeoRaster.t` |  |
| <a name="fld-hillshade.band"></a>`band` | `int` |  |
| <a name="fld-hillshade.azimuthdeg"></a>`azimuthDeg` | `real` |  |
| <a name="fld-hillshade.altitudedeg"></a>`altitudeDeg` | `real` |  |
| <a name="fld-hillshade.zfactor"></a>`zFactor` | `real` |  |
| <a name="fld-hillshade.scale"></a>`scale` | `real` |  |

### <a name="val-hillshademulti"></a>`hillshadeMulti`

```sml
val hillshadeMulti : {
  dem : GeoRaster.t,
  band : int,
  altitudeDeg : real,
  zFactor : real,
  scale : real
} -> GeoRaster.t
```

`hillshadeMulti spec` computes multi-directional weighted hillshade in `[0.0, 255.0]`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range or `zFactor`/`scale` are non-positive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hillshademulti.dem"></a>`dem` | `GeoRaster.t` |  |
| <a name="fld-hillshademulti.band"></a>`band` | `int` |  |
| <a name="fld-hillshademulti.altitudedeg"></a>`altitudeDeg` | `real` |  |
| <a name="fld-hillshademulti.zfactor"></a>`zFactor` | `real` |  |
| <a name="fld-hillshademulti.scale"></a>`scale` | `real` |  |

### <a name="val-tri"></a>`tri`

```sml
val tri : {
  dem : GeoRaster.t,
  band : int
} -> GeoRaster.t
```

`tri {dem, band}` computes Riley's Terrain Ruggedness Index over each 3x3 window.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tri.dem"></a>`dem` | `GeoRaster.t` |  |
| <a name="fld-tri.band"></a>`band` | `int` |  |

### <a name="val-tpi"></a>`tpi`

```sml
val tpi : {
  dem : GeoRaster.t,
  band : int
} -> GeoRaster.t
```

`tpi {dem, band}` computes the Topographic Position Index (`center - mean(neighbors)`).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tpi.dem"></a>`dem` | `GeoRaster.t` |  |
| <a name="fld-tpi.band"></a>`band` | `int` |  |

### <a name="val-roughness"></a>`roughness`

```sml
val roughness : {
  dem : GeoRaster.t,
  band : int
} -> GeoRaster.t
```

`roughness {dem, band}` computes local elevation range `max(3x3) - min(3x3)`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-roughness.dem"></a>`dem` | `GeoRaster.t` |  |
| <a name="fld-roughness.band"></a>`band` | `int` |  |

## Elevation contours and viewshed

### <a name="val-contours"></a>`contours`

```sml
val contours : {
  dem : GeoRaster.t,
  band : int,
  interval : real,
  base : real
} -> (real * GeoGeom.t) list
```

`contours {dem, band, interval, base}` extracts Marching Squares isolines at `base + k * interval`.

Produces non-crossing chains closing cleanly on DEM boundaries or interior loops.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range or `interval <= 0.0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-contours.dem"></a>`dem` | `GeoRaster.t` |  |
| <a name="fld-contours.band"></a>`band` | `int` |  |
| <a name="fld-contours.interval"></a>`interval` | `real` |  |
| <a name="fld-contours.base"></a>`base` | `real` |  |

### <a name="val-contourbands"></a>`contourBands`

```sml
val contourBands : {
  dem : GeoRaster.t,
  band : int,
  levels : real vector
} -> contour_band list
```

`contourBands {dem, band, levels}` extracts filled polygon bands between consecutive thresholds.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range or `levels` has fewer than 2 sorted thresholds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-contourbands.dem"></a>`dem` | `GeoRaster.t` |  |
| <a name="fld-contourbands.band"></a>`band` | `int` |  |
| <a name="fld-contourbands.levels"></a>`levels` | `real vector` |  |

### <a name="val-viewshed"></a>`viewshed`

```sml
val viewshed : {
  dem : GeoRaster.t,
  band : int,
  observerX : real,
  observerY : real,
  observerHeight : real,
  targetHeight : real,
  maxRadius : real option,
  earthCurvature : bool,
  refractionCoeff : real
} -> GeoRaster.t
```

`viewshed spec` computes a binary `U8` visibility mask (`1` visible, `0` hidden, `255` NoData).

Accounts for observer/target heights, optional `maxRadius`, and Earth curvature/refraction.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range or observer coordinates are outside `dem`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-viewshed.dem"></a>`dem` | `GeoRaster.t` |  |
| <a name="fld-viewshed.band"></a>`band` | `int` |  |
| <a name="fld-viewshed.observerx"></a>`observerX` | `real` |  |
| <a name="fld-viewshed.observery"></a>`observerY` | `real` |  |
| <a name="fld-viewshed.observerheight"></a>`observerHeight` | `real` |  |
| <a name="fld-viewshed.targetheight"></a>`targetHeight` | `real` |  |
| <a name="fld-viewshed.maxradius"></a>`maxRadius` | `real option` |  |
| <a name="fld-viewshed.earthcurvature"></a>`earthCurvature` | `bool` |  |
| <a name="fld-viewshed.refractioncoeff"></a>`refractionCoeff` | `real` |  |

## D8 hydrological analysis

### <a name="val-fillsinks"></a>`fillSinks`

```sml
val fillSinks : {
  dem : GeoRaster.t,
  band : int
} -> GeoRaster.t
```

`fillSinks {dem, band}` fills topographic depressions via Barnes et al. (2014) Priority-Flood.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range.

**Example** `let val dem = GeoRaster.tabulate {width = 3, height = 3, bandCount = 1, bandType = GeoRaster.F64, geotransform = GeoRaster.identityGeotransform, crs = NONE, noData = NONE} (fn (_, x, y) => if x = 1 andalso y = 1 then 1.0 else 5.0) val f = RasterDem.fillSinks {dem = dem, band = 0} in Real.>= (GeoRaster.getSample (f, 0, 1, 1), 5.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fillsinks.dem"></a>`dem` | `GeoRaster.t` |  |
| <a name="fld-fillsinks.band"></a>`band` | `int` |  |

### <a name="val-flowdirection"></a>`flowDirection`

```sml
val flowDirection : {
  dem : GeoRaster.t,
  band : int
} -> GeoRaster.t
```

`flowDirection {dem, band}` computes D8 flow directions (`1,2,4,8,16,32,64,128`, `0` pit/outlet, `255` NoData).

Resolves flat plateaus toward their outlets to yield an acyclic drainage network.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `band` is out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flowdirection.dem"></a>`dem` | `GeoRaster.t` |  |
| <a name="fld-flowdirection.band"></a>`band` | `int` |  |

### <a name="val-flowaccumulation"></a>`flowAccumulation`

```sml
val flowAccumulation : {
  flowDir : GeoRaster.t
} -> GeoRaster.t
```

`flowAccumulation {flowDir}` computes contributing cell counts (including self, `>= 1.0`) via Kahn sort.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `flowDir` contains invalid D8 direction codes or cycles.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flowaccumulation.flowdir"></a>`flowDir` | `GeoRaster.t` |  |

### <a name="val-extractstreams"></a>`extractStreams`

```sml
val extractStreams : {
  flowAccum : GeoRaster.t,
  flowDir : GeoRaster.t,
  threshold : real
} -> GeoGeom.t
```

`extractStreams {flowAccum, flowDir, threshold}` extracts connected stream `LineString` reaches.

Traces D8 paths for all cells with `flowAccum >= threshold`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if raster dimensions differ or `threshold <= 0.0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractstreams.flowaccum"></a>`flowAccum` | `GeoRaster.t` |  |
| <a name="fld-extractstreams.flowdir"></a>`flowDir` | `GeoRaster.t` |  |
| <a name="fld-extractstreams.threshold"></a>`threshold` | `real` |  |

### <a name="val-watersheds"></a>`watersheds`

```sml
val watersheds : {
  flowDir : GeoRaster.t,
  pourPoints : (int * GeoGeom.coord) list
} -> GeoRaster.t
```

`watersheds {flowDir, pourPoints}` delineates contributing `S32` basin IDs draining to `pourPoints`.

Unassigned or NoData cells carry NoData `~1`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid `flowDir` codes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-watersheds.flowdir"></a>`flowDir` | `GeoRaster.t` |  |
| <a name="fld-watersheds.pourpoints"></a>`pourPoints` | `(int * GeoGeom.coord) list` |  |

## See also

[`GEO_RASTER`](../sig/GEO_RASTER.md), [`RASTER_OPS`](../sig/RASTER_OPS.md), `GEO_GEOM`

---

<sub>Generated by runedoc from lib/gis/raster/raster\_dem\_sig.sml; do not edit.</sub>
