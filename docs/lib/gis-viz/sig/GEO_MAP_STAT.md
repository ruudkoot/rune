# signature GEO_MAP_STAT

[Geospatial Visualization and Cartography](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_MAP_STAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/gis/viz/geo\_map\_stat\_sig.sml](../../../../lib/gis/viz/geo_map_stat_sig.sml) |

## Synopsis

```sml
signature GEO_MAP_STAT
structure GeoMapStat :> GEO_MAP_STAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoMapStat`](../str/GeoMapStat.md) | Polymorphic statistical cartography combinators: classified choropleths, graduated bubbles, geodesic flow arcs, H3 hexagonal spatial binning, and VizFigure faceting (docs/plans/lib/gis.md, M18). | [lib/gis/viz/geo\_map\_stat.sml](../../../../lib/gis/viz/geo_map_stat.sml) |

Polymorphic statistical cartography combinators: classified choropleths
(Fisher-Jenks, Quantile, Equal, StdDev, Head-Tail), graduated bubbles,
geodesic flow arcs, H3 hexagonal spatial binning, and VizFigure faceting.

![Heterogeneous VizFigure dashboard composing a GeoMap.toPanel choropleth, a metric bar chart, and a drainage DAG panel.](../fig/GEO_MAP_STAT-overview.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val th = VizTheme.publication
  val rows = Vector.fromList GeoWorld.worldCountries
  val m = GeoMap.withFontBook book
    (GeoMap.withSize (250.0, 196.0)
      (GeoMap.withTitle "GDP / Capita (Fisher-Jenks)"
        (GeoMap.withGraticule GeoMap.defaultGraticuleOptions
          (choroplethBy {
            layerId = "gdp",
            featureId = #iso3,
            geometry = #geometry,
            value = fn c => SOME (#gdpPerCapitaK c),
            method = ClassJenks,
            numClasses = 4,
            colormap = ColorPalette.viridis,
            noDataColor = NONE,
            noDataLabel = NONE,
            legendTitle = SOME "$k",
            precision = SOME 0,
            stroke = SOME Color.white,
            strokeWidthPt = 0.4
          } rows GeoMap.empty))))
  val chartW = 190.0
  val chartH = 94.0
  val bars = [
    ("North America", 58.0, 4),
    ("Europe", 42.0, 0),
    ("Asia", 24.0, 2),
    ("South America", 12.0, 5)
  ]
  val chartNodes = List.tabulate (List.length bars, fn i =>
    let
      val (lbl, v, ci) = List.nth (bars, i)
      val y = 26.0 + Real.fromInt i * 16.0
      val bw = (v / 65.0) * 92.0
      val col = Vector.sub (ColorPalette.okabeIto, ci)
      val para = FontLayout.layoutParagraph {
        book = book, typeface = #typeface th, sizePt = 7.0,
        maxWidthPt = NONE, lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } lbl
    in
      Draw.Group [
        Draw.Paragraph {origin = Geom2d.pt (10.0, y + 1.0), paragraph = para, paint = Draw.Solid Color.black},
        Draw.Fill {
          contours = DrawPath.rect {minX = 84.0, minY = y, maxX = 84.0 + bw, maxY = y + 10.0},
          rule = Draw.NonZero,
          paint = Draw.Solid col
        }
      ]
    end)
  val cTitle = Draw.Paragraph {
    origin = Geom2d.pt (10.0, 8.0),
    paragraph = FontLayout.layoutParagraph {
      book = book, typeface = #typeface th, sizePt = 8.5,
      maxWidthPt = NONE, lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
      wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
    } "Regional Mean Index",
    paint = Draw.Solid Color.black
  }
  val chartPanel = VizFigure.fromScene {
    widthPt = chartW, heightPt = chartH, background = SOME Color.white,
    root = Draw.Group (cTitle :: chartNodes)
  }
  val dagNodes = [
    Draw.Paragraph {
      origin = Geom2d.pt (10.0, 8.0),
      paragraph = FontLayout.layoutParagraph {
        book = book, typeface = #typeface th, sizePt = 8.5,
        maxWidthPt = NONE, lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } "Drainage Network Topology",
      paint = Draw.Solid Color.black
    },
    Draw.Stroke {
      contours = [
        [Geom2d.SegLine (Geom2d.pt (42.0, 38.0), Geom2d.pt (95.0, 58.0))],
        [Geom2d.SegLine (Geom2d.pt (148.0, 38.0), Geom2d.pt (95.0, 58.0))],
        [Geom2d.SegLine (Geom2d.pt (95.0, 58.0), Geom2d.pt (95.0, 80.0))]
      ],
      style = {widthPt = 1.3, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
      paint = Draw.Solid (Color.fromRgb8 (70, 120, 175))
    }
  ] @ List.map (fn (cx, cy, col) =>
    Draw.FillAndStroke {
      contours = DrawPath.circle (Geom2d.pt (cx, cy), 6.5),
      rule = Draw.NonZero,
      fill = Draw.Solid col,
      style = {widthPt = 0.8, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [], dashOffset = 0.0},
      stroke = Draw.Solid Color.white
    }) [
      (42.0, 38.0, Vector.sub (ColorPalette.okabeIto, 4)),
      (148.0, 38.0, Vector.sub (ColorPalette.okabeIto, 4)),
      (95.0, 58.0, Vector.sub (ColorPalette.okabeIto, 2)),
      (95.0, 80.0, Vector.sub (ColorPalette.okabeIto, 5))
    ]
  val dagPanel = VizFigure.fromScene {
    widthPt = chartW, heightPt = chartH, background = SOME Color.white,
    root = Draw.Group dagNodes
  }
  val rightCol = VizFigure.col 8.0 [VizFigure.single chartPanel, VizFigure.single dagPanel]
in
  VizFigure.toDraw book (VizFigure.withTitle "Geospatial VizFigure Dashboard"
    (VizFigure.row 8.0 [VizFigure.single (GeoMap.toPanel m), rightCol]))
end
```

</details>

## Contents

[Types](#types) &middot;
[Classification helper](#classification-helper) &middot;
[Polymorphic thematic mapping combinators](#polymorphic-thematic-mapping-combinators)

## Interface

<pre>
signature GEO_MAP_STAT =
sig
  datatype <a href="#type-class_method">class_method</a> =
      <a href="#con-classequal">ClassEqual</a>
    | <a href="#con-classquantile">ClassQuantile</a>
    | <a href="#con-classjenks">ClassJenks</a>
    | <a href="#con-classstddev">ClassStdDev</a>
    | <a href="#con-classheadtail">ClassHeadTail</a>
    | <a href="#con-classmanual">ClassManual</a> of real vector
    | <a href="#con-classcontinuous">ClassContinuous</a>
  datatype <a href="#type-bin_agg">bin_agg</a> =
      <a href="#con-aggcount">AggCount</a>
    | <a href="#con-aggsum">AggSum</a>
    | <a href="#con-aggmean">AggMean</a>
    | <a href="#con-aggmin">AggMin</a>
    | <a href="#con-aggmax">AggMax</a>
  val <a href="#val-classifyscale">classifyScale</a> : {
    <a href="#fld-classifyscale.values">values</a> : real vector,
    <a href="#fld-classifyscale.method">method</a> : class_method,
    <a href="#fld-classifyscale.numclasses">numClasses</a> : int,
    <a href="#fld-classifyscale.palette">palette</a> : Color.t vector,
    <a href="#fld-classifyscale.colormap">colormap</a> : (real * Color.t) list
  } -&gt; {
    colorScale : VizScale.color_scale,
    domain : real * real,
    breaks : real vector option
  }
  val <a href="#val-choroplethby">choroplethBy</a> : {
    <a href="#fld-choroplethby.layerid">layerId</a> : string,
    <a href="#fld-choroplethby.featureid">featureId</a> : 'row -&gt; string,
    <a href="#fld-choroplethby.geometry">geometry</a> : 'row -&gt; GeoGeom.t,
    <a href="#fld-choroplethby.value">value</a> : 'row -&gt; real option,
    <a href="#fld-choroplethby.method">method</a> : class_method,
    <a href="#fld-choroplethby.numclasses">numClasses</a> : int,
    <a href="#fld-choroplethby.colormap">colormap</a> : (real * Color.t) list,
    <a href="#fld-choroplethby.nodatacolor">noDataColor</a> : Color.t option,
    <a href="#fld-choroplethby.nodatalabel">noDataLabel</a> : string option,
    <a href="#fld-choroplethby.legendtitle">legendTitle</a> : string option,
    <a href="#fld-choroplethby.precision">precision</a> : int option,
    <a href="#fld-choroplethby.stroke">stroke</a> : Color.t option,
    <a href="#fld-choroplethby.strokewidthpt">strokeWidthPt</a> : real
  } -&gt; 'row vector -&gt; GeoMap.t -&gt; GeoMap.t
  val <a href="#val-bubblesby">bubblesBy</a> : {
    <a href="#fld-bubblesby.layerid">layerId</a> : string,
    <a href="#fld-bubblesby.lonlat">lonLat</a> : 'row -&gt; real * real,
    <a href="#fld-bubblesby.value">value</a> : 'row -&gt; real,
    <a href="#fld-bubblesby.sizescale">sizeScale</a> : VizScale.size_scale,
    <a href="#fld-bubblesby.radiusrangept">radiusRangePt</a> : real * real,
    <a href="#fld-bubblesby.fill">fill</a> : Color.t,
    <a href="#fld-bubblesby.stroke">stroke</a> : Color.t,
    <a href="#fld-bubblesby.strokewidthpt">strokeWidthPt</a> : real,
    <a href="#fld-bubblesby.legendtitle">legendTitle</a> : string option
  } -&gt; 'row vector -&gt; GeoMap.t -&gt; GeoMap.t
  val <a href="#val-arcsby">arcsBy</a> : {
    <a href="#fld-arcsby.layerid">layerId</a> : string,
    <a href="#fld-arcsby.arcid">arcId</a> : 'row -&gt; string,
    <a href="#fld-arcsby.fromlonlat">fromLonLat</a> : 'row -&gt; real * real,
    <a href="#fld-arcsby.tolonlat">toLonLat</a> : 'row -&gt; real * real,
    <a href="#fld-arcsby.value">value</a> : 'row -&gt; real option,
    <a href="#fld-arcsby.colormap">colormap</a> : (real * Color.t) list option,
    <a href="#fld-arcsby.defaultcolor">defaultColor</a> : Color.t,
    <a href="#fld-arcsby.widthpt">widthPt</a> : real,
    <a href="#fld-arcsby.arrow">arrow</a> : DrawArrow.spec option,
    <a href="#fld-arcsby.arrowsizept">arrowSizePt</a> : real,
    <a href="#fld-arcsby.segments">segments</a> : int
  } -&gt; 'row vector -&gt; GeoMap.t -&gt; GeoMap.t
  val <a href="#val-h3binby">h3BinBy</a> : {
    <a href="#fld-h3binby.layerid">layerId</a> : string,
    <a href="#fld-h3binby.lonlat">lonLat</a> : 'row -&gt; real * real,
    <a href="#fld-h3binby.weight">weight</a> : ('row -&gt; real) option,
    <a href="#fld-h3binby.resolution">resolution</a> : int,
    <a href="#fld-h3binby.agg">agg</a> : bin_agg,
    <a href="#fld-h3binby.method">method</a> : class_method,
    <a href="#fld-h3binby.numclasses">numClasses</a> : int,
    <a href="#fld-h3binby.colormap">colormap</a> : (real * Color.t) list,
    <a href="#fld-h3binby.stroke">stroke</a> : Color.t option,
    <a href="#fld-h3binby.strokewidthpt">strokeWidthPt</a> : real,
    <a href="#fld-h3binby.legendtitle">legendTitle</a> : string option
  } -&gt; 'row vector -&gt; GeoMap.t -&gt; GeoMap.t
  val <a href="#val-facetmaps">facetMaps</a> : {
    <a href="#fld-facetmaps.facetby">facetBy</a> : 'row -&gt; string,
    <a href="#fld-facetmaps.cols">cols</a> : int,
    <a href="#fld-facetmaps.gappt">gapPt</a> : real,
    <a href="#fld-facetmaps.title">title</a> : string option,
    <a href="#fld-facetmaps.theme">theme</a> : VizTheme.t option,
    <a href="#fld-facetmaps.panelsize">panelSize</a> : (real * real) option,
    <a href="#fld-facetmaps.sharedextent">sharedExtent</a> : bool,
    <a href="#fld-facetmaps.buildmap">buildMap</a> : string * 'row vector * GeoMap.t -&gt; GeoMap.t
  } -&gt; 'row vector -&gt; GeoMap.t -&gt; VizFigure.t
end
</pre>

## Types

### <a name="type-class_method"></a>`class_method`

```sml
datatype class_method =
    ClassEqual
  | ClassQuantile
  | ClassJenks
  | ClassStdDev
  | ClassHeadTail
  | ClassManual of real vector
  | ClassContinuous
```

Classification method for thematic choropleth and H3 hex-bin maps.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-classequal"></a>`ClassEqual` |  | Equal-width intervals spanning `[min, max]`. |
| <a name="con-classquantile"></a>`ClassQuantile` |  | Equal-count quantile intervals. |
| <a name="con-classjenks"></a>`ClassJenks` |  | Exact Fisher-Jenks natural breaks minimizing within-class SSD. |
| <a name="con-classstddev"></a>`ClassStdDev` |  | Standard-deviation intervals centered at the sample mean. |
| <a name="con-classheadtail"></a>`ClassHeadTail` |  | Jiang (2013) recursive head/tail breaks for heavy-tailed distributions. |
| <a name="con-classmanual"></a>`ClassManual` | `real vector` | Caller-supplied sorted ascending break edges `#[b_0, ..., b_k]`. |
| <a name="con-classcontinuous"></a>`ClassContinuous` |  | Continuous perceptual Oklab gradient over `[min, max]`. |

### <a name="type-bin_agg"></a>`bin_agg`

```sml
datatype bin_agg =
    AggCount
  | AggSum
  | AggMean
  | AggMin
  | AggMax
```

Aggregation reducer applied to row values inside each H3 hexagonal bin.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-aggcount"></a>`AggCount` |  | Count of rows falling in each H3 cell. |
| <a name="con-aggsum"></a>`AggSum` |  | Sum of row weights falling in each H3 cell. |
| <a name="con-aggmean"></a>`AggMean` |  | Arithmetic mean of row weights in each H3 cell. |
| <a name="con-aggmin"></a>`AggMin` |  | Minimum row weight in each H3 cell. |
| <a name="con-aggmax"></a>`AggMax` |  | Maximum row weight in each H3 cell. |

## Classification helper

### <a name="val-classifyscale"></a>`classifyScale`

```sml
val classifyScale : {
  values : real vector,
  method : class_method,
  numClasses : int,
  palette : Color.t vector,
  colormap : (real * Color.t) list
} -> {
  colorScale : VizScale.color_scale,
  domain : real * real,
  breaks : real vector option
}
```

`classifyScale cfg` computes a [`VizScale.color_scale`](../../viz/sig/VIZ_SCALE.md#type-color_scale), data domain, and break edges for `values`.

Uses [`VizScale.Binned`](../../viz/sig/VIZ_SCALE.md#con-binned) for classified methods and [`VizScale.Sequential`](../../viz/sig/VIZ_SCALE.md#con-sequential) for [`ClassContinuous`](#con-classcontinuous).

![Comparison of ClassJenks, ClassQuantile, ClassEqual, and ClassHeadTail choropleth classifications.](../fig/GEO_MAP_STAT-val-classifyscale.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val rows = Vector.fromList GeoWorld.worldCountries
  val methods = [
    ("Fisher-Jenks", ClassJenks),
    ("Quantile", ClassQuantile),
    ("Equal Interval", ClassEqual),
    ("Head-Tail", ClassHeadTail)
  ]
  val panels = List.map (fn (lbl, meth) =>
    VizFigure.single (GeoMap.toPanel (
      GeoMap.withFontBook book
        (GeoMap.withSize (210.0, 128.0)
          (GeoMap.withLegend GeoMap.LegendNone
            (GeoMap.withTitle lbl
              (choroplethBy {
                layerId = "gdp",
                featureId = #iso3,
                geometry = #geometry,
                value = fn c => SOME (#gdpPerCapitaK c),
                method = meth,
                numClasses = 4,
                colormap = ColorPalette.viridis,
                noDataColor = NONE,
                noDataLabel = NONE,
                legendTitle = NONE,
                precision = SOME 0,
                stroke = SOME Color.white,
                strokeWidthPt = 0.35
              } rows GeoMap.empty))))))) methods
in
  VizFigure.toDraw book (VizFigure.withTitle "Choropleth Classification Comparison"
    (VizFigure.grid {rows = 2, cols = 2, gapPt = 8.0} panels))
end
```

</details>

**Example** `let val r = GeoMapStat.classifyScale {values = Vector.fromList [1.0, 2.0, 10.0, 11.0], method = GeoMapStat.ClassJenks, numClasses = 2, palette = ColorPalette.okabeIto, colormap = ColorPalette.viridis} in case #colorScale r of VizScale.Binned {breaks, colors} => Vector.length breaks = 3 andalso Vector.length colors = 2 | _ => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-classifyscale.values"></a>`values` | `real vector` |  |
| <a name="fld-classifyscale.method"></a>`method` | `class_method` |  |
| <a name="fld-classifyscale.numclasses"></a>`numClasses` | `int` |  |
| <a name="fld-classifyscale.palette"></a>`palette` | `Color.t vector` |  |
| <a name="fld-classifyscale.colormap"></a>`colormap` | `(real * Color.t) list` |  |

## Polymorphic thematic mapping combinators

### <a name="val-choroplethby"></a>`choroplethBy`

```sml
val choroplethBy : {
  layerId : string,
  featureId : 'row -> string,
  geometry : 'row -> GeoGeom.t,
  value : 'row -> real option,
  method : class_method,
  numClasses : int,
  colormap : (real * Color.t) list,
  noDataColor : Color.t option,
  noDataLabel : string option,
  legendTitle : string option,
  precision : int option,
  stroke : Color.t option,
  strokeWidthPt : real
} -> 'row vector -> GeoMap.t -> GeoMap.t
```

`choroplethBy cfg rows m` classifies `#value` across `rows` and adds a choropleth layer with legend to `m`.

![World choropleth produced by choroplethBy using ClassJenks (k = 5) and ColorPalette.plasma.](../fig/GEO_MAP_STAT-val-choroplethby.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val rows = Vector.fromList GeoWorld.worldCountries
  val m = GeoMap.withFontBook book
    (GeoMap.withTitle "Global GDP per Capita (choroplethBy)"
      (GeoMap.withSize (460.0, 240.0)
        (GeoMap.withGraticule GeoMap.defaultGraticuleOptions
          (choroplethBy {
            layerId = "gdp",
            featureId = #iso3,
            geometry = #geometry,
            value = fn c => SOME (#gdpPerCapitaK c),
            method = ClassJenks,
            numClasses = 5,
            colormap = ColorPalette.plasma,
            noDataColor = NONE,
            noDataLabel = NONE,
            legendTitle = SOME "GDP/cap ($k)",
            precision = SOME 0,
            stroke = SOME Color.white,
            strokeWidthPt = 0.4
          } rows GeoMap.empty))))
in
  GeoMap.toDraw m
end
```

</details>

**Example** `let val rows = Vector.fromList GeoWorld.worldCountries val m = GeoMapStat.choroplethBy {layerId = "gdp", featureId = #iso3, geometry = #geometry, value = fn c => SOME (#gdpPerCapitaK c), method = GeoMapStat.ClassJenks, numClasses = 4, colormap = ColorPalette.viridis, noDataColor = NONE, noDataLabel = NONE, legendTitle = SOME "GDP/cap", precision = SOME 1, stroke = SOME Color.white, strokeWidthPt = 0.4} rows GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-choroplethby.layerid"></a>`layerId` | `string` |  |
| <a name="fld-choroplethby.featureid"></a>`featureId` | `'row -> string` |  |
| <a name="fld-choroplethby.geometry"></a>`geometry` | `'row -> GeoGeom.t` |  |
| <a name="fld-choroplethby.value"></a>`value` | `'row -> real option` |  |
| <a name="fld-choroplethby.method"></a>`method` | `class_method` |  |
| <a name="fld-choroplethby.numclasses"></a>`numClasses` | `int` |  |
| <a name="fld-choroplethby.colormap"></a>`colormap` | `(real * Color.t) list` |  |
| <a name="fld-choroplethby.nodatacolor"></a>`noDataColor` | `Color.t option` |  |
| <a name="fld-choroplethby.nodatalabel"></a>`noDataLabel` | `string option` |  |
| <a name="fld-choroplethby.legendtitle"></a>`legendTitle` | `string option` |  |
| <a name="fld-choroplethby.precision"></a>`precision` | `int option` |  |
| <a name="fld-choroplethby.stroke"></a>`stroke` | `Color.t option` |  |
| <a name="fld-choroplethby.strokewidthpt"></a>`strokeWidthPt` | `real` |  |

### <a name="val-bubblesby"></a>`bubblesBy`

```sml
val bubblesBy : {
  layerId : string,
  lonLat : 'row -> real * real,
  value : 'row -> real,
  sizeScale : VizScale.size_scale,
  radiusRangePt : real * real,
  fill : Color.t,
  stroke : Color.t,
  strokeWidthPt : real,
  legendTitle : string option
} -> 'row vector -> GeoMap.t -> GeoMap.t
```

`bubblesBy cfg rows m` adds a graduated-symbol bubble layer with automatic size legend to `m`.

![Proportional city population symbols generated via bubblesBy with VizScale.AreaLinear.](../fig/GEO_MAP_STAT-val-bubblesby.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val rows = Vector.fromList GeoWorld.majorCities
  val base = GeoMap.withFontBook book
    (GeoMap.withTitle "Major World Cities (bubblesBy)"
      (GeoMap.withSize (460.0, 240.0)
        (GeoMap.withGraticule GeoMap.defaultGraticuleOptions
          (GeoMap.addPolygons {
            id = "land",
            features = [{id = "w", geometry = GeoWorld.worldOutline, style = NONE}],
            defaultStyle = {fill = SOME (Color.fromRgb8 (232, 236, 230)), stroke = SOME (Color.fromRgb8 (145, 155, 150)), strokeWidthPt = 0.45, dash = []}
          } GeoMap.empty))))
  val m = bubblesBy {
    layerId = "cities",
    lonLat = fn c => (#lonDeg c, #latDeg c),
    value = #populationM,
    sizeScale = VizScale.AreaLinear,
    radiusRangePt = (2.0, 10.0),
    fill = Color.withAlpha 0.55 (Vector.sub (ColorPalette.okabeIto, 4)),
    stroke = Color.fromRgb8 (20, 45, 80),
    strokeWidthPt = 0.65,
    legendTitle = SOME "Population (M)"
  } rows base
in
  GeoMap.toDraw m
end
```

</details>

**Example** `let val rows = Vector.fromList GeoWorld.majorCities val m = GeoMapStat.bubblesBy {layerId = "cities", lonLat = fn c => (#lonDeg c, #latDeg c), value = #populationM, sizeScale = VizScale.AreaLinear, radiusRangePt = (2.0, 9.0), fill = Color.withAlpha 0.5 Color.black, stroke = Color.black, strokeWidthPt = 0.7, legendTitle = SOME "Pop (M)"} rows GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bubblesby.layerid"></a>`layerId` | `string` |  |
| <a name="fld-bubblesby.lonlat"></a>`lonLat` | `'row -> real * real` |  |
| <a name="fld-bubblesby.value"></a>`value` | `'row -> real` |  |
| <a name="fld-bubblesby.sizescale"></a>`sizeScale` | `VizScale.size_scale` |  |
| <a name="fld-bubblesby.radiusrangept"></a>`radiusRangePt` | `real * real` |  |
| <a name="fld-bubblesby.fill"></a>`fill` | `Color.t` |  |
| <a name="fld-bubblesby.stroke"></a>`stroke` | `Color.t` |  |
| <a name="fld-bubblesby.strokewidthpt"></a>`strokeWidthPt` | `real` |  |
| <a name="fld-bubblesby.legendtitle"></a>`legendTitle` | `string option` |  |

### <a name="val-arcsby"></a>`arcsBy`

```sml
val arcsBy : {
  layerId : string,
  arcId : 'row -> string,
  fromLonLat : 'row -> real * real,
  toLonLat : 'row -> real * real,
  value : 'row -> real option,
  colormap : (real * Color.t) list option,
  defaultColor : Color.t,
  widthPt : real,
  arrow : DrawArrow.spec option,
  arrowSizePt : real,
  segments : int
} -> 'row vector -> GeoMap.t -> GeoMap.t
```

`arcsBy cfg rows m` adds geodesic flow arcs derived from `rows` onto `m`.

**Example** `let val rows = Vector.fromList [{id = "a1", src = (~74.0, 40.7), dst = (~0.1, 51.5), w = 10.0}] val m = GeoMapStat.arcsBy {layerId = "flows", arcId = #id, fromLonLat = #src, toLonLat = #dst, value = fn r => SOME (#w r), colormap = SOME ColorPalette.plasma, defaultColor = Color.black, widthPt = 1.2, arrow = NONE, arrowSizePt = 6.0, segments = 20} rows GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arcsby.layerid"></a>`layerId` | `string` |  |
| <a name="fld-arcsby.arcid"></a>`arcId` | `'row -> string` |  |
| <a name="fld-arcsby.fromlonlat"></a>`fromLonLat` | `'row -> real * real` |  |
| <a name="fld-arcsby.tolonlat"></a>`toLonLat` | `'row -> real * real` |  |
| <a name="fld-arcsby.value"></a>`value` | `'row -> real option` |  |
| <a name="fld-arcsby.colormap"></a>`colormap` | `(real * Color.t) list option` |  |
| <a name="fld-arcsby.defaultcolor"></a>`defaultColor` | `Color.t` |  |
| <a name="fld-arcsby.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-arcsby.arrow"></a>`arrow` | `DrawArrow.spec option` |  |
| <a name="fld-arcsby.arrowsizept"></a>`arrowSizePt` | `real` |  |
| <a name="fld-arcsby.segments"></a>`segments` | `int` |  |

### <a name="val-h3binby"></a>`h3BinBy`

```sml
val h3BinBy : {
  layerId : string,
  lonLat : 'row -> real * real,
  weight : ('row -> real) option,
  resolution : int,
  agg : bin_agg,
  method : class_method,
  numClasses : int,
  colormap : (real * Color.t) list,
  stroke : Color.t option,
  strokeWidthPt : real,
  legendTitle : string option
} -> 'row vector -> GeoMap.t -> GeoMap.t
```

`h3BinBy cfg rows m` aggregates `rows` into Uber H3 hexagons at `resolution` and colors them via `method`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `resolution` is outside `0..15`.

![Spatial H3 hexagonal binning (h3BinBy) aggregating global city populations at resolution 1.](../fig/GEO_MAP_STAT-val-h3binby.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val rows = Vector.fromList GeoWorld.majorCities
  val base = GeoMap.withFontBook book
    (GeoMap.withTitle "H3 Spatial Aggregation of Global Cities (Res 1)"
      (GeoMap.withSize (460.0, 240.0)
        (GeoMap.withGraticule GeoMap.defaultGraticuleOptions
          (GeoMap.addPolygons {
            id = "land",
            features = [{id = "w", geometry = GeoWorld.worldOutline, style = NONE}],
            defaultStyle = {fill = SOME (Color.fromRgb8 (236, 238, 234)), stroke = SOME (Color.fromRgb8 (155, 160, 155)), strokeWidthPt = 0.45, dash = []}
          } GeoMap.empty))))
  val m = h3BinBy {
    layerId = "h3pop",
    lonLat = fn c => (#lonDeg c, #latDeg c),
    weight = SOME #populationM,
    resolution = 1,
    agg = AggSum,
    method = ClassQuantile,
    numClasses = 4,
    colormap = ColorPalette.viridis,
    stroke = SOME Color.white,
    strokeWidthPt = 0.5,
    legendTitle = SOME "City Pop Sum (M)"
  } rows base
in
  GeoMap.toDraw m
end
```

</details>

**Example** `let val rows = Vector.fromList GeoWorld.majorCities val m = GeoMapStat.h3BinBy {layerId = "h3pop", lonLat = fn c => (#lonDeg c, #latDeg c), weight = SOME #populationM, resolution = 1, agg = GeoMapStat.AggSum, method = GeoMapStat.ClassQuantile, numClasses = 3, colormap = ColorPalette.viridis, stroke = SOME Color.white, strokeWidthPt = 0.5, legendTitle = SOME "Pop Sum"} rows GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-h3binby.layerid"></a>`layerId` | `string` |  |
| <a name="fld-h3binby.lonlat"></a>`lonLat` | `'row -> real * real` |  |
| <a name="fld-h3binby.weight"></a>`weight` | `('row -> real) option` |  |
| <a name="fld-h3binby.resolution"></a>`resolution` | `int` |  |
| <a name="fld-h3binby.agg"></a>`agg` | `bin_agg` |  |
| <a name="fld-h3binby.method"></a>`method` | `class_method` |  |
| <a name="fld-h3binby.numclasses"></a>`numClasses` | `int` |  |
| <a name="fld-h3binby.colormap"></a>`colormap` | `(real * Color.t) list` |  |
| <a name="fld-h3binby.stroke"></a>`stroke` | `Color.t option` |  |
| <a name="fld-h3binby.strokewidthpt"></a>`strokeWidthPt` | `real` |  |
| <a name="fld-h3binby.legendtitle"></a>`legendTitle` | `string option` |  |

### <a name="val-facetmaps"></a>`facetMaps`

```sml
val facetMaps : {
  facetBy : 'row -> string,
  cols : int,
  gapPt : real,
  title : string option,
  theme : VizTheme.t option,
  panelSize : (real * real) option,
  sharedExtent : bool,
  buildMap : string * 'row vector * GeoMap.t -> GeoMap.t
} -> 'row vector -> GeoMap.t -> VizFigure.t
```

`facetMaps cfg rows baseMap` groups `rows` by `facetBy` and arranges per-facet maps in a [`VizFigure.grid`](../../viz/sig/VIZ_FIGURE.md#val-grid).

![2 x 2 small-multiples grid (facetMaps) comparing continental country GDP choropleths.](../fig/GEO_MAP_STAT-val-facetmaps.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val subset = Vector.fromList (List.filter (fn c =>
    #continent c = "Europe" orelse #continent c = "South America"
    orelse #continent c = "Africa" orelse #continent c = "Asia") GeoWorld.worldCountries)
  val fig = facetMaps {
    facetBy = #continent,
    cols = 2,
    gapPt = 8.0,
    title = SOME "Continental GDP Choropleths (facetMaps)",
    theme = SOME VizTheme.publication,
    panelSize = SOME (210.0, 140.0),
    sharedExtent = false,
    buildMap = fn (_, rs, baseM) =>
      choroplethBy {
        layerId = "gdp",
        featureId = #iso3,
        geometry = #geometry,
        value = fn c => SOME (#gdpPerCapitaK c),
        method = ClassQuantile,
        numClasses = 4,
        colormap = ColorPalette.viridis,
        noDataColor = NONE,
        noDataLabel = NONE,
        legendTitle = NONE,
        precision = SOME 0,
        stroke = SOME Color.white,
        strokeWidthPt = 0.4
      } rs (GeoMap.withLegend GeoMap.LegendNone baseM)
  } subset GeoMap.empty
in
  VizFigure.toDraw book fig
end
```

</details>

**Example** `let val rows = Vector.fromList (List.take (GeoWorld.worldCountries, 6)) val fig = GeoMapStat.facetMaps {facetBy = #continent, cols = 2, gapPt = 8.0, title = SOME "By Continent", theme = NONE, panelSize = SOME (180.0, 120.0), sharedExtent = false, buildMap = fn (_, rs, m) => GeoMap.addPolygons {id = "c", features = Vector.foldr (fn (c, acc) => {id = #iso3 c, geometry = #geometry c, style = NONE} :: acc) [] rs, defaultStyle = {fill = SOME Color.black, stroke = NONE, strokeWidthPt = 0.4, dash = []}} m} rows GeoMap.empty val comp = VizFigure.compile (FontBook.default ()) fig in Vector.length (#panels comp) >= 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-facetmaps.facetby"></a>`facetBy` | `'row -> string` |  |
| <a name="fld-facetmaps.cols"></a>`cols` | `int` |  |
| <a name="fld-facetmaps.gappt"></a>`gapPt` | `real` |  |
| <a name="fld-facetmaps.title"></a>`title` | `string option` |  |
| <a name="fld-facetmaps.theme"></a>`theme` | `VizTheme.t option` |  |
| <a name="fld-facetmaps.panelsize"></a>`panelSize` | `(real * real) option` |  |
| <a name="fld-facetmaps.sharedextent"></a>`sharedExtent` | `bool` |  |
| <a name="fld-facetmaps.buildmap"></a>`buildMap` | `string * 'row vector * GeoMap.t -> GeoMap.t` |  |

## See also

[`GEO_MAP`](../sig/GEO_MAP.md), `VIZ_SCALE`, `VIZ_LEGEND`, `VIZ_FIGURE`, `H3`

---

<sub>Generated by runedoc from lib/gis/viz/geo\_map\_stat\_sig.sml; do not edit.</sub>
