# signature GEO_ANIM

[Geospatial Visualization and Cartography](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_ANIM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/gis/viz/geo\_anim\_sig.sml](../../../../lib/gis/viz/geo_anim_sig.sml) |

## Synopsis

```sml
signature GEO_ANIM
structure GeoAnim :> GEO_ANIM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoAnim`](../str/GeoAnim.md) | Pure geospatial animation helpers: Orthographic globe rotation frames, projection parameter morphing, interpolated temporal choropleths, frame samplers for APNG export, and dirty bounding boxes for partial rasterization (docs/plans/lib/gis.md, M18). | [lib/gis/viz/geo\_anim.sml](../../../../lib/gis/viz/geo_anim.sml) |

Pure geospatial animation helpers: Orthographic globe rotation frames,
projection parameter morphing, interpolated temporal choropleths,
frame samplers for APNG export, and dirty bounding boxes for partial
rasterization.

## Contents

[Types](#types) &middot;
[Easing and frame sampling](#easing-and-frame-sampling) &middot;
[Globe rotation, projection morphing, and temporal choropleths](#globe-rotation-projection-morphing-and-temporal-choropleths) &middot;
[Dirty region diffing for DrawRaster.clipRectPx](#dirty-region-diffing-for-drawrastercliprectpx)

## Interface

<pre>
signature GEO_ANIM =
sig
  datatype <a href="#type-easing">easing</a> =
      <a href="#con-easelinear">EaseLinear</a>
    | <a href="#con-easeinoutquad">EaseInOutQuad</a>
    | <a href="#con-easeinoutcubic">EaseInOutCubic</a>
    | <a href="#con-easeoutcubic">EaseOutCubic</a>
    | <a href="#con-easeinoutsine">EaseInOutSine</a>
    | <a href="#con-easecustom">EaseCustom</a> of real -&gt; real
  val <a href="#val-evaleasing">evalEasing</a> : easing -&gt; real -&gt; real
  val <a href="#val-sampleframes">sampleFrames</a> : int -&gt; (real -&gt; GeoMap.t) -&gt; Draw.scene vector
  val <a href="#val-rotateglobeframes">rotateGlobeFrames</a> : {
    <a href="#fld-rotateglobeframes.frames">frames</a> : int,
    <a href="#fld-rotateglobeframes.startlondeg">startLonDeg</a> : real,
    <a href="#fld-rotateglobeframes.endlondeg">endLonDeg</a> : real,
    <a href="#fld-rotateglobeframes.startlatdeg">startLatDeg</a> : real,
    <a href="#fld-rotateglobeframes.endlatdeg">endLatDeg</a> : real,
    <a href="#fld-rotateglobeframes.startrolldeg">startRollDeg</a> : real,
    <a href="#fld-rotateglobeframes.endrolldeg">endRollDeg</a> : real,
    <a href="#fld-rotateglobeframes.easing">easing</a> : easing,
    <a href="#fld-rotateglobeframes.basemap">baseMap</a> : GeoMap.t
  } -&gt; Draw.scene vector
  val <a href="#val-morphprojframes">morphProjFrames</a> : {
    <a href="#fld-morphprojframes.frames">frames</a> : int,
    <a href="#fld-morphprojframes.fromparams">fromParams</a> : {
      lon0Deg : real,
      lat0Deg : real,
      rollDeg : real,
      extent : GeoGeom.bbox option
    },
    <a href="#fld-morphprojframes.toparams">toParams</a> : {
      lon0Deg : real,
      lat0Deg : real,
      rollDeg : real,
      extent : GeoGeom.bbox option
    },
    <a href="#fld-morphprojframes.easing">easing</a> : easing,
    <a href="#fld-morphprojframes.basemap">baseMap</a> : GeoMap.t
  } -&gt; Draw.scene vector
  val <a href="#val-temporalchoroplethframes">temporalChoroplethFrames</a> : {
    <a href="#fld-temporalchoroplethframes.frames">frames</a> : int,
    <a href="#fld-temporalchoroplethframes.layerid">layerId</a> : string,
    <a href="#fld-temporalchoroplethframes.features">features</a> : {
      id : string,
      geometry : GeoGeom.t,
      series : (real * real) list
    } list,
    <a href="#fld-temporalchoroplethframes.colorscale">colorScale</a> : VizScale.color_scale,
    <a href="#fld-temporalchoroplethframes.domain">domain</a> : real * real,
    <a href="#fld-temporalchoroplethframes.nodatacolor">noDataColor</a> : Color.t,
    <a href="#fld-temporalchoroplethframes.nodatalabel">noDataLabel</a> : string option,
    <a href="#fld-temporalchoroplethframes.legendtitle">legendTitle</a> : (real -&gt; string) option,
    <a href="#fld-temporalchoroplethframes.precision">precision</a> : int option,
    <a href="#fld-temporalchoroplethframes.stroke">stroke</a> : Color.t option,
    <a href="#fld-temporalchoroplethframes.strokewidthpt">strokeWidthPt</a> : real,
    <a href="#fld-temporalchoroplethframes.easing">easing</a> : easing,
    <a href="#fld-temporalchoroplethframes.basemap">baseMap</a> : GeoMap.t
  } -&gt; Draw.scene vector
  val <a href="#val-mapdiff">mapDiff</a> : GeoMap.compiled_map * GeoMap.compiled_map -&gt; Geom2d.box list
  val <a href="#val-dirtyrectspx">dirtyRectsPx</a> : {
    <a href="#fld-dirtyrectspx.dpi">dpi</a> : real,
    <a href="#fld-dirtyrectspx.padpt">padPt</a> : real
  } -&gt; GeoMap.compiled_map * GeoMap.compiled_map -&gt; DrawRaster.rect_px list
end
</pre>

## Types

### <a name="type-easing"></a>`easing`

```sml
datatype easing =
    EaseLinear
  | EaseInOutQuad
  | EaseInOutCubic
  | EaseOutCubic
  | EaseInOutSine
  | EaseCustom of real -> real
```

Easing curve mapping normalized progress `t in [0, 1]` to `[0, 1]`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-easelinear"></a>`EaseLinear` |  | Constant-speed linear progression `t`. |
| <a name="con-easeinoutquad"></a>`EaseInOutQuad` |  | Symmetric quadratic ease-in and ease-out. |
| <a name="con-easeinoutcubic"></a>`EaseInOutCubic` |  | Symmetric cubic ease-in and ease-out. |
| <a name="con-easeoutcubic"></a>`EaseOutCubic` |  | Decelerating cubic ease-out. |
| <a name="con-easeinoutsine"></a>`EaseInOutSine` |  | Smooth sinusoidal ease-in and ease-out. |
| <a name="con-easecustom"></a>`EaseCustom` | `real -> real` | User-supplied easing function over `[0, 1]`. |

## Easing and frame sampling

### <a name="val-evaleasing"></a>`evalEasing`

```sml
val evalEasing : easing -> real -> real
```

`evalEasing e t` evaluates easing curve `e` on clamped progress `t in [0.0, 1.0]`.

**Example** `Real.== (GeoAnim.evalEasing GeoAnim.EaseInOutCubic 0.0, 0.0) andalso Real.== (GeoAnim.evalEasing GeoAnim.EaseInOutCubic 1.0, 1.0)`

### <a name="val-sampleframes"></a>`sampleFrames`

```sml
val sampleFrames : int -> (real -> GeoMap.t) -> Draw.scene vector
```

`sampleFrames n mkMap` samples `n` [`Draw.scene`](../../draw/sig/DRAW.md#type-scene) frames across `t in [0.0, 1.0]` ready for [`DrawRaster`](../../draw/str/DrawRaster.md) and APNG encoding.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `n < 1`.

**Example** `let val frames = GeoAnim.sampleFrames 3 (fn t => GeoMap.withTitle (Real.toString t) GeoMap.empty) in Vector.length frames = 3 end`

## Globe rotation, projection morphing, and temporal choropleths

### <a name="val-rotateglobeframes"></a>`rotateGlobeFrames`

```sml
val rotateGlobeFrames : {
  frames : int,
  startLonDeg : real,
  endLonDeg : real,
  startLatDeg : real,
  endLatDeg : real,
  startRollDeg : real,
  endRollDeg : real,
  easing : easing,
  baseMap : GeoMap.t
} -> Draw.scene vector
```

`rotateGlobeFrames cfg` renders `frames` Orthographic globe frames rotating smoothly across `t in [0.0, 1.0]`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `frames < 1` or angles are invalid.

![Keyframe strip (t = 0.0, 0.33, 0.67, 1.0) of an Orthographic globe rotating from the Americas to East Asia.](../fig/GEO_ANIM-val-rotateglobeframes.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val grat : GeoMap.graticule_options = {
    lonStepDeg = 45.0, latStepDeg = 30.0,
    lonRangeDeg = (~180.0, 180.0), latRangeDeg = (~60.0, 60.0),
    minorDivisions = 1, majorWidthPt = 0.35,
    majorColor = Color.fromRgb8 (195, 205, 215), minorColor = NONE,
    showLabels = false, labelSizePt = 6.0,
    drawBorder = true, borderColor = SOME (Color.fromRgb8 (80, 95, 110))
  }
  val base = GeoMap.withFontBook book
    (GeoMap.withSize (115.0, 115.0)
      (GeoMap.withPadding {top = 6.0, right = 6.0, bottom = 6.0, left = 6.0}
        (GeoMap.withGraticule grat
          (GeoMap.addSpherePolygons {
            id = "w",
            features = [{id = "w", polygon = GeoWorld.worldSphere, style = NONE}],
            defaultStyle = {fill = SOME (Color.fromRgb8 (165, 195, 168)), stroke = SOME (Color.fromRgb8 (60, 80, 65)), strokeWidthPt = 0.4, dash = []}
          } GeoMap.empty))))
  val frames = rotateGlobeFrames {
    frames = 4,
    startLonDeg = ~75.0,
    endLonDeg = 105.0,
    startLatDeg = 20.0,
    endLatDeg = 20.0,
    startRollDeg = 0.0,
    endRollDeg = 0.0,
    easing = EaseInOutSine,
    baseMap = base
  }
  val panels = Vector.foldr (fn (sc, acc) => VizFigure.single (VizFigure.fromScene sc) :: acc) [] frames
in
  VizFigure.toDraw book (VizFigure.withTitle "Rotating Orthographic Globe Keyframes" (VizFigure.row 6.0 panels))
end
```

</details>

**Example** `let val base = GeoMap.addSpherePolygons {id = "w", features = [{id = "w", polygon = GeoWorld.worldSphere, style = NONE}], defaultStyle = {fill = SOME Color.black, stroke = NONE, strokeWidthPt = 0.5, dash = []}} (GeoMap.withSize (120.0, 120.0) GeoMap.empty) val fs = GeoAnim.rotateGlobeFrames {frames = 3, startLonDeg = ~30.0, endLonDeg = 30.0, startLatDeg = 20.0, endLatDeg = 20.0, startRollDeg = 0.0, endRollDeg = 0.0, easing = GeoAnim.EaseInOutSine, baseMap = base} in Vector.length fs = 3 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rotateglobeframes.frames"></a>`frames` | `int` |  |
| <a name="fld-rotateglobeframes.startlondeg"></a>`startLonDeg` | `real` |  |
| <a name="fld-rotateglobeframes.endlondeg"></a>`endLonDeg` | `real` |  |
| <a name="fld-rotateglobeframes.startlatdeg"></a>`startLatDeg` | `real` |  |
| <a name="fld-rotateglobeframes.endlatdeg"></a>`endLatDeg` | `real` |  |
| <a name="fld-rotateglobeframes.startrolldeg"></a>`startRollDeg` | `real` |  |
| <a name="fld-rotateglobeframes.endrolldeg"></a>`endRollDeg` | `real` |  |
| <a name="fld-rotateglobeframes.easing"></a>`easing` | `easing` |  |
| <a name="fld-rotateglobeframes.basemap"></a>`baseMap` | `GeoMap.t` |  |

### <a name="val-morphprojframes"></a>`morphProjFrames`

```sml
val morphProjFrames : {
  frames : int,
  fromParams : {
    lon0Deg : real,
    lat0Deg : real,
    rollDeg : real,
    extent : GeoGeom.bbox option
  },
  toParams : {
    lon0Deg : real,
    lat0Deg : real,
    rollDeg : real,
    extent : GeoGeom.bbox option
  },
  easing : easing,
  baseMap : GeoMap.t
} -> Draw.scene vector
```

`morphProjFrames cfg` smoothly interpolates projection center, roll, and optional extent across `t in [0.0, 1.0]`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `frames < 1` or parameters are invalid.

![Keyframe strip interpolating projection center and geographic extent across three frames via morphProjFrames.](../fig/GEO_ANIM-val-morphprojframes.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val base = GeoMap.withFontBook book
    (GeoMap.withSize (148.0, 108.0)
      (GeoMap.withPadding {top = 6.0, right = 6.0, bottom = 6.0, left = 6.0}
        (GeoMap.withCrs (Crs.fromProjString "+proj=laea +datum=WGS84 +units=m +no_defs")
          (GeoMap.withGraticule GeoMap.defaultGraticuleOptions
            (GeoMap.addPolygons {
              id = "land",
              features = [{id = "w", geometry = GeoWorld.worldOutline, style = NONE}],
              defaultStyle = {fill = SOME (Color.fromRgb8 (205, 220, 208)), stroke = SOME (Color.fromRgb8 (70, 90, 75)), strokeWidthPt = 0.45, dash = []}
            } GeoMap.empty)))))
  val frames = morphProjFrames {
    frames = 3,
    fromParams = {
      lon0Deg = ~80.0, lat0Deg = 35.0, rollDeg = 0.0,
      extent = SOME {minX = ~130.0, minY = 5.0, maxX = ~40.0, maxY = 60.0}
    },
    toParams = {
      lon0Deg = 15.0, lat0Deg = 48.0, rollDeg = 0.0,
      extent = SOME {minX = ~15.0, minY = 30.0, maxX = 45.0, maxY = 65.0}
    },
    easing = EaseInOutCubic,
    baseMap = base
  }
  val panels = Vector.foldr (fn (sc, acc) => VizFigure.single (VizFigure.fromScene sc) :: acc) [] frames
in
  VizFigure.toDraw book (VizFigure.withTitle "Projection & Extent Morph Keyframes" (VizFigure.row 8.0 panels))
end
```

</details>

**Example** `let val fs = GeoAnim.morphProjFrames {frames = 3, fromParams = {lon0Deg = 0.0, lat0Deg = 0.0, rollDeg = 0.0, extent = NONE}, toParams = {lon0Deg = 60.0, lat0Deg = 10.0, rollDeg = 0.0, extent = NONE}, easing = GeoAnim.EaseInOutCubic, baseMap = GeoMap.withSize (160.0, 100.0) GeoMap.empty} in Vector.length fs = 3 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-morphprojframes.frames"></a>`frames` | `int` |  |
| <a name="fld-morphprojframes.fromparams"></a>`fromParams` | `{ lon0Deg : real, lat0Deg : real, rollDeg : real, extent : GeoGeom.bbox option }` |  |
| <a name="fld-morphprojframes.toparams"></a>`toParams` | `{ lon0Deg : real, lat0Deg : real, rollDeg : real, extent : GeoGeom.bbox option }` |  |
| <a name="fld-morphprojframes.easing"></a>`easing` | `easing` |  |
| <a name="fld-morphprojframes.basemap"></a>`baseMap` | `GeoMap.t` |  |

### <a name="val-temporalchoroplethframes"></a>`temporalChoroplethFrames`

```sml
val temporalChoroplethFrames : {
  frames : int,
  layerId : string,
  features : {
    id : string,
    geometry : GeoGeom.t,
    series : (real * real) list
  } list,
  colorScale : VizScale.color_scale,
  domain : real * real,
  noDataColor : Color.t,
  noDataLabel : string option,
  legendTitle : (real -> string) option,
  precision : int option,
  stroke : Color.t option,
  strokeWidthPt : real,
  easing : easing,
  baseMap : GeoMap.t
} -> Draw.scene vector
```

`temporalChoroplethFrames cfg` renders `frames` scenes linearly interpolating time-series feature values.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `frames < 1`.

![Temporal choropleth keyframe strip interpolating regional values from 2000 to 2020.](../fig/GEO_ANIM-val-temporalchoroplethframes.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val eu = List.filter (fn c => #continent c = "Europe") GeoWorld.worldCountries
  val feats = List.map (fn c =>
    let val v0 = #gdpPerCapitaK c * 0.65
        val v1 = #gdpPerCapitaK c * 1.15
    in {id = #iso3 c, geometry = #geometry c, series = [(2000.0, v0), (2020.0, v1)]} end) eu
  val base = GeoMap.withFontBook book
    (GeoMap.withLegend GeoMap.LegendNone
      (GeoMap.withExtent {minX = ~12.0, minY = 35.0, maxX = 32.0, maxY = 62.0}
        (GeoMap.withSize (148.0, 118.0) (GeoMap.withCrs (Crs.fromEpsg 8857) GeoMap.empty))))
  val frames = temporalChoroplethFrames {
    frames = 3,
    layerId = "gdp_ts",
    features = feats,
    colorScale = VizScale.Sequential ColorPalette.viridis,
    domain = (10.0, 85.0),
    noDataColor = Color.fromRgb8 (215, 220, 225),
    noDataLabel = NONE,
    legendTitle = SOME (fn yr => "Year " ^ Int.toString (Real.round yr)),
    precision = SOME 0,
    stroke = SOME Color.white,
    strokeWidthPt = 0.4,
    easing = EaseLinear,
    baseMap = base
  }
  val panels = Vector.foldr (fn (sc, acc) => VizFigure.single (VizFigure.fromScene sc) :: acc) [] frames
in
  VizFigure.toDraw book (VizFigure.withTitle "Temporal Choropleth Keyframes (2000 -> 2020)" (VizFigure.row 8.0 panels))
end
```

</details>

**Example** `let val sq = Wkt.fromString "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0))" val fs = GeoAnim.temporalChoroplethFrames {frames = 3, layerId = "ts", features = [{id = "a", geometry = sq, series = [(0.0, 0.0), (1.0, 10.0)]}], colorScale = VizScale.Sequential ColorPalette.viridis, domain = (0.0, 10.0), noDataColor = Color.black, noDataLabel = NONE, legendTitle = NONE, precision = SOME 1, stroke = SOME Color.white, strokeWidthPt = 0.5, easing = GeoAnim.EaseLinear, baseMap = GeoMap.withSize (160.0, 120.0) GeoMap.empty} in Vector.length fs = 3 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-temporalchoroplethframes.frames"></a>`frames` | `int` |  |
| <a name="fld-temporalchoroplethframes.layerid"></a>`layerId` | `string` |  |
| <a name="fld-temporalchoroplethframes.features"></a>`features` | `{ id : string, geometry : GeoGeom.t, series : (real * real) list } list` |  |
| <a name="fld-temporalchoroplethframes.colorscale"></a>`colorScale` | `VizScale.color_scale` |  |
| <a name="fld-temporalchoroplethframes.domain"></a>`domain` | `real * real` |  |
| <a name="fld-temporalchoroplethframes.nodatacolor"></a>`noDataColor` | `Color.t` |  |
| <a name="fld-temporalchoroplethframes.nodatalabel"></a>`noDataLabel` | `string option` |  |
| <a name="fld-temporalchoroplethframes.legendtitle"></a>`legendTitle` | `(real -> string) option` |  |
| <a name="fld-temporalchoroplethframes.precision"></a>`precision` | `int option` |  |
| <a name="fld-temporalchoroplethframes.stroke"></a>`stroke` | `Color.t option` |  |
| <a name="fld-temporalchoroplethframes.strokewidthpt"></a>`strokeWidthPt` | `real` |  |
| <a name="fld-temporalchoroplethframes.easing"></a>`easing` | `easing` |  |
| <a name="fld-temporalchoroplethframes.basemap"></a>`baseMap` | `GeoMap.t` |  |

## Dirty region diffing for DrawRaster.clipRectPx

### <a name="val-mapdiff"></a>`mapDiff`

```sml
val mapDiff : GeoMap.compiled_map * GeoMap.compiled_map -> Geom2d.box list
```

`mapDiff (cm0, cm1)` computes merged screen-space dirty bounding boxes between compiled maps `cm0` and `cm1`.

![Dirty bounding box computed by mapDiff highlighting only the modified feature region between two compiled frames.](../fig/GEO_ANIM-val-mapdiff.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val sqL = Wkt.fromString "POLYGON ((-30 -10, -10 -10, -10 10, -30 10, -30 -10))"
  val sqR = Wkt.fromString "POLYGON ((10 -10, 30 -10, 30 10, 10 10, 10 -10))"
  fun mk (title, vL, vR) =
    GeoMap.withFontBook book
      (GeoMap.withTitle title
        (GeoMap.withLegend GeoMap.LegendNone
          (GeoMap.withExtent {minX = ~40.0, minY = ~18.0, maxX = 40.0, maxY = 18.0}
            (GeoMap.withSize (210.0, 125.0)
              (GeoMap.withCrs Crs.crs84
                (GeoMap.addChoropleth {
                  id = "c",
                  features = [{id = "L", geometry = sqL, value = SOME vL}, {id = "R", geometry = sqR, value = SOME vR}],
                  colorScale = VizScale.Sequential ColorPalette.viridis,
                  domain = (0.0, 100.0),
                  noDataColor = Color.black, noDataLabel = NONE, legendTitle = NONE,
                  precision = NONE, stroke = SOME Color.white, strokeWidthPt = 0.6
                } GeoMap.empty))))))
  val cm0 = GeoMap.compile (mk ("Frame t0", 20.0, 85.0))
  val cm1 = GeoMap.compile (mk ("Frame t1 + Dirty Rect", 20.0, 15.0))
  val dirty = mapDiff (cm0, cm1)
  val dirtyOverlay = List.map (fn bx =>
    Draw.FillAndStroke {
      contours = DrawPath.rect bx,
      rule = Draw.NonZero,
      fill = Draw.Solid (Color.withAlpha 0.14 (Vector.sub (ColorPalette.okabeIto, 5))),
      style = {widthPt = 1.6, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [4.0, 2.5], dashOffset = 0.0},
      stroke = Draw.Solid (Vector.sub (ColorPalette.okabeIto, 5))
    }) dirty
  val sc1 = GeoMap.scene cm1
  val sc1Annotated = {
    widthPt = #widthPt sc1,
    heightPt = #heightPt sc1,
    background = #background sc1,
    root = Draw.Group (#root sc1 :: dirtyOverlay)
  }
in
  VizFigure.toDraw book (VizFigure.withTitle "Incremental Frame Diff (mapDiff)"
    (VizFigure.row 8.0 [VizFigure.single (VizFigure.fromScene (GeoMap.scene cm0)),
                        VizFigure.single (VizFigure.fromScene sc1Annotated)]))
end
```

</details>

**Example** `let val cm = GeoMap.compile GeoMap.empty in List.null (GeoAnim.mapDiff (cm, cm)) end`

### <a name="val-dirtyrectspx"></a>`dirtyRectsPx`

```sml
val dirtyRectsPx : {
  dpi : real,
  padPt : real
} -> GeoMap.compiled_map * GeoMap.compiled_map -> DrawRaster.rect_px list
```

`dirtyRectsPx cfg (cm0, cm1)` converts `mapDiff (cm0, cm1)` padded by `padPt` into [`DrawRaster.rect_px`](../../draw/sig/DRAW_RASTER.md#type-rect_px) boxes.

**Example** `let val cm = GeoMap.compile GeoMap.empty in List.null (GeoAnim.dirtyRectsPx {dpi = 72.0, padPt = 2.0} (cm, cm)) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dirtyrectspx.dpi"></a>`dpi` | `real` |  |
| <a name="fld-dirtyrectspx.padpt"></a>`padPt` | `real` |  |

## See also

[`GEO_MAP`](../sig/GEO_MAP.md), `DRAW_RASTER`, [`GEO_WORLD`](../sig/GEO_WORLD.md)

---

<sub>Generated by runedoc from lib/gis/viz/geo\_anim\_sig.sml; do not edit.</sub>
