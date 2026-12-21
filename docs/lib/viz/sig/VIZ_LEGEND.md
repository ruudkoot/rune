# signature VIZ_LEGEND

[Visualization Primitives](../README.md) &rsaquo; Graphics &rsaquo; **VIZ_LEGEND**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/viz/viz\_legend\_sig.sml](../../../../lib/viz/viz_legend_sig.sml) |

## Synopsis

```sml
signature VIZ_LEGEND
structure VizLegend :> VIZ_LEGEND
```

| Implementation |  | Source |
| --- | --- | --- |
| [`VizLegend`](../str/VizLegend.md) |  | [lib/viz/viz\_legend.sml](../../../../lib/viz/viz_legend.sml) |

Shared discrete swatch/shape/line legends, continuous Oklab colorbars,
and nested bubble/node-size legends with interactive picking tags.

## Contents

[Types](#types) &middot;
[Discrete legends, colorbars, and size legends](#discrete-legends-colorbars-and-size-legends)

## Interface

<pre>
signature VIZ_LEGEND =
sig
  datatype <a href="#type-marker_shape">marker_shape</a> =
      <a href="#con-markercircle">MarkerCircle</a>
    | <a href="#con-markersquare">MarkerSquare</a>
    | <a href="#con-markertriangle">MarkerTriangle</a>
    | <a href="#con-markerdiamond">MarkerDiamond</a>
    | <a href="#con-markerplus">MarkerPlus</a>
    | <a href="#con-markercross">MarkerCross</a>
    | <a href="#con-markernone">MarkerNone</a>
  type <a href="#type-entry">entry</a> = {
    <a href="#fld-entry.label">label</a> : string,
    <a href="#fld-entry.color">color</a> : Color.t,
    <a href="#fld-entry.dash">dash</a> : real list,
    <a href="#fld-entry.ispatch">isPatch</a> : bool,
    <a href="#fld-entry.marker">marker</a> : marker_shape,
    <a href="#fld-entry.tagid">tagId</a> : int
  }
  type <a href="#type-measured">measured</a> = {
    <a href="#fld-measured.widthpt">widthPt</a> : real,
    <a href="#fld-measured.heightpt">heightPt</a> : real,
    <a href="#fld-measured.items">items</a> : (entry * FontLayout.paragraph) list
  }
  datatype <a href="#type-orientation">orientation</a> =
      <a href="#con-vertical">Vertical</a>
    | <a href="#con-horizontal">Horizontal</a>
  type <a href="#type-colorbar_spec">colorbar_spec</a> = {
    <a href="#fld-colorbar_spec.colorscale">colorScale</a> : VizScale.color_scale,
    <a href="#fld-colorbar_spec.minval">minVal</a> : real,
    <a href="#fld-colorbar_spec.maxval">maxVal</a> : real,
    <a href="#fld-colorbar_spec.label">label</a> : string option,
    <a href="#fld-colorbar_spec.orientation">orientation</a> : orientation
  }
  type <a href="#type-size_legend_spec">size_legend_spec</a> = {
    <a href="#fld-size_legend_spec.sizescale">sizeScale</a> : VizScale.size_scale,
    <a href="#fld-size_legend_spec.domain">domain</a> : real * real,
    <a href="#fld-size_legend_spec.radiusrangept">radiusRangePt</a> : real * real,
    <a href="#fld-size_legend_spec.values">values</a> : real list,
    <a href="#fld-size_legend_spec.title">title</a> : string option,
    <a href="#fld-size_legend_spec.fillcolor">fillColor</a> : Color.t,
    <a href="#fld-size_legend_spec.strokecolor">strokeColor</a> : Color.t
  }
  type <a href="#type-binned_legend_spec">binned_legend_spec</a> = {
    <a href="#fld-binned_legend_spec.breaks">breaks</a> : real vector,
    <a href="#fld-binned_legend_spec.colors">colors</a> : Color.t vector,
    <a href="#fld-binned_legend_spec.title">title</a> : string option,
    <a href="#fld-binned_legend_spec.nodatacolor">noDataColor</a> : Color.t option,
    <a href="#fld-binned_legend_spec.nodatalabel">noDataLabel</a> : string option,
    <a href="#fld-binned_legend_spec.precision">precision</a> : int option
  }
  val <a href="#val-markernode">markerNode</a> : marker_shape * Geom2d.point * real * Color.t * Color.t * real -&gt; Draw.node
  val <a href="#val-measure">measure</a> : {
    <a href="#fld-measure.book">book</a> : FontBook.t,
    <a href="#fld-measure.theme">theme</a> : VizTheme.t,
    <a href="#fld-measure.fontsizept">fontSizePt</a> : real,
    <a href="#fld-measure.entries">entries</a> : entry list
  } -&gt; measured
  val <a href="#val-build">build</a> : {
    <a href="#fld-build.theme">theme</a> : VizTheme.t,
    <a href="#fld-build.origin">origin</a> : Geom2d.point,
    <a href="#fld-build.fontsizept">fontSizePt</a> : real,
    <a href="#fld-build.measured">measured</a> : measured
  } -&gt; Draw.node
  val <a href="#val-buildcolorbar">buildColorbar</a> : {
    <a href="#fld-buildcolorbar.book">book</a> : FontBook.t,
    <a href="#fld-buildcolorbar.theme">theme</a> : VizTheme.t,
    <a href="#fld-buildcolorbar.rect">rect</a> : Geom2d.box,
    <a href="#fld-buildcolorbar.fontsizept">fontSizePt</a> : real,
    <a href="#fld-buildcolorbar.spec">spec</a> : colorbar_spec
  } -&gt; Draw.node
  val <a href="#val-buildsizelegend">buildSizeLegend</a> : {
    <a href="#fld-buildsizelegend.book">book</a> : FontBook.t,
    <a href="#fld-buildsizelegend.theme">theme</a> : VizTheme.t,
    <a href="#fld-buildsizelegend.origin">origin</a> : Geom2d.point,
    <a href="#fld-buildsizelegend.fontsizept">fontSizePt</a> : real,
    <a href="#fld-buildsizelegend.spec">spec</a> : size_legend_spec
  } -&gt; {node : Draw.node, widthPt : real, heightPt : real}
  val <a href="#val-buildbinnedlegend">buildBinnedLegend</a> : {
    <a href="#fld-buildbinnedlegend.book">book</a> : FontBook.t,
    <a href="#fld-buildbinnedlegend.theme">theme</a> : VizTheme.t,
    <a href="#fld-buildbinnedlegend.origin">origin</a> : Geom2d.point,
    <a href="#fld-buildbinnedlegend.fontsizept">fontSizePt</a> : real,
    <a href="#fld-buildbinnedlegend.spec">spec</a> : binned_legend_spec
  } -&gt; {node : Draw.node, widthPt : real, heightPt : real}
end
</pre>

## Types

### <a name="type-marker_shape"></a>`marker_shape`

```sml
datatype marker_shape =
    MarkerCircle
  | MarkerSquare
  | MarkerTriangle
  | MarkerDiamond
  | MarkerPlus
  | MarkerCross
  | MarkerNone
```

Glyph shape drawn inside discrete legend entries.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-markercircle"></a>`MarkerCircle` |  | Filled circular point marker. |
| <a name="con-markersquare"></a>`MarkerSquare` |  | Filled axis-aligned square marker. |
| <a name="con-markertriangle"></a>`MarkerTriangle` |  | Filled upward equilateral triangle marker. |
| <a name="con-markerdiamond"></a>`MarkerDiamond` |  | Filled rotated diamond marker. |
| <a name="con-markerplus"></a>`MarkerPlus` |  | Stroked horizontal-and-vertical plus crosshair. |
| <a name="con-markercross"></a>`MarkerCross` |  | Stroked diagonal cross marker. |
| <a name="con-markernone"></a>`MarkerNone` |  | Suppresses point markers. |

### <a name="type-entry"></a>`entry`

```sml
type entry = {
  label : string,
  color : Color.t,
  dash : real list,
  isPatch : bool,
  marker : marker_shape,
  tagId : int
}
```

Single discrete legend item describing label, color, dash pattern, patch vs. line swatch, marker, and optional picking tag ID.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry.label"></a>`label` | `string` |  |
| <a name="fld-entry.color"></a>`color` | `Color.t` |  |
| <a name="fld-entry.dash"></a>`dash` | `real list` |  |
| <a name="fld-entry.ispatch"></a>`isPatch` | `bool` |  |
| <a name="fld-entry.marker"></a>`marker` | `marker_shape` |  |
| <a name="fld-entry.tagid"></a>`tagId` | `int` |  |

### <a name="type-measured"></a>`measured`

```sml
type measured = {
  widthPt : real,
  heightPt : real,
  items : (entry * FontLayout.paragraph) list
}
```

Pre-measured discrete legend card geometry and laid-out entry labels.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-measured.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-measured.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-measured.items"></a>`items` | `(entry * FontLayout.paragraph) list` |  |

### <a name="type-orientation"></a>`orientation`

```sml
datatype orientation =
    Vertical
  | Horizontal
```

Axis orientation for continuous gradient colorbars.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vertical"></a>`Vertical` |  | Vertical bar from bottom (`minVal`) to top (`maxVal`) with ticks on the right. |
| <a name="con-horizontal"></a>`Horizontal` |  | Horizontal bar from left (`minVal`) to right (`maxVal`) with ticks below. |

### <a name="type-colorbar_spec"></a>`colorbar_spec`

```sml
type colorbar_spec = {
  colorScale : VizScale.color_scale,
  minVal : real,
  maxVal : real,
  label : string option,
  orientation : orientation
}
```

Specification for a continuous perceptual Oklab colorbar.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-colorbar_spec.colorscale"></a>`colorScale` | `VizScale.color_scale` |  |
| <a name="fld-colorbar_spec.minval"></a>`minVal` | `real` |  |
| <a name="fld-colorbar_spec.maxval"></a>`maxVal` | `real` |  |
| <a name="fld-colorbar_spec.label"></a>`label` | `string option` |  |
| <a name="fld-colorbar_spec.orientation"></a>`orientation` | `orientation` |  |

### <a name="type-size_legend_spec"></a>`size_legend_spec`

```sml
type size_legend_spec = {
  sizeScale : VizScale.size_scale,
  domain : real * real,
  radiusRangePt : real * real,
  values : real list,
  title : string option,
  fillColor : Color.t,
  strokeColor : Color.t
}
```

Specification for a nested bubble or node-size legend.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-size_legend_spec.sizescale"></a>`sizeScale` | `VizScale.size_scale` |  |
| <a name="fld-size_legend_spec.domain"></a>`domain` | `real * real` |  |
| <a name="fld-size_legend_spec.radiusrangept"></a>`radiusRangePt` | `real * real` |  |
| <a name="fld-size_legend_spec.values"></a>`values` | `real list` |  |
| <a name="fld-size_legend_spec.title"></a>`title` | `string option` |  |
| <a name="fld-size_legend_spec.fillcolor"></a>`fillColor` | `Color.t` |  |
| <a name="fld-size_legend_spec.strokecolor"></a>`strokeColor` | `Color.t` |  |

### <a name="type-binned_legend_spec"></a>`binned_legend_spec`

```sml
type binned_legend_spec = {
  breaks : real vector,
  colors : Color.t vector,
  title : string option,
  noDataColor : Color.t option,
  noDataLabel : string option,
  precision : int option
}
```

Specification for a discrete-bin choropleth swatch legend.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-binned_legend_spec.breaks"></a>`breaks` | `real vector` | Sorted ascending bin edges of length `k + 1`. |
| <a name="fld-binned_legend_spec.colors"></a>`colors` | `Color.t vector` | Fill colors of length `k` corresponding to each bin. |
| <a name="fld-binned_legend_spec.title"></a>`title` | `string option` | Optional legend card heading. |
| <a name="fld-binned_legend_spec.nodatacolor"></a>`noDataColor` | `Color.t option` | Optional swatch color for missing / NoData values. |
| <a name="fld-binned_legend_spec.nodatalabel"></a>`noDataLabel` | `string option` | Optional label for the NoData swatch (defaults to `"No Data"`). |
| <a name="fld-binned_legend_spec.precision"></a>`precision` | `int option` | Optional fixed decimal digits for formatted bin bounds. |

## Discrete legends, colorbars, and size legends

### <a name="val-markernode"></a>`markerNode`

```sml
val markerNode : marker_shape * Geom2d.point * real * Color.t * Color.t * real -> Draw.node
```

`markerNode (shape, pt, radiusPt, fillCol, strokeCol, strokeW)` builds a [`Draw.node`](../../draw/sig/DRAW.md#type-node) for `shape` centered at `pt`.

### <a name="val-measure"></a>`measure`

```sml
val measure : {
  book : FontBook.t,
  theme : VizTheme.t,
  fontSizePt : real,
  entries : entry list
} -> measured
```

`measure cfg` shapes all legend labels and computes the discrete legend card dimensions.

**Example** `let val m = measure {book = FontBook.default (), theme = VizTheme.publication, fontSizePt = 8.5, entries = [{label = "A", color = Color.black, dash = [], isPatch = false, marker = MarkerCircle, tagId = 1}]} in #widthPt m > 20.0 andalso #heightPt m > 15.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-measure.book"></a>`book` | `FontBook.t` |  |
| <a name="fld-measure.theme"></a>`theme` | `VizTheme.t` |  |
| <a name="fld-measure.fontsizept"></a>`fontSizePt` | `real` |  |
| <a name="fld-measure.entries"></a>`entries` | `entry list` |  |

### <a name="val-build"></a>`build`

```sml
val build : {
  theme : VizTheme.t,
  origin : Geom2d.point,
  fontSizePt : real,
  measured : measured
} -> Draw.node
```

`build cfg` renders a measured discrete legend card at `#origin cfg` with [`Draw.Tagged`](../../draw/sig/DRAW.md#con-tagged) picking boxes when `#tagId >= 0`.

![Combined discrete swatch/line legend, vertical Oklab colorbar, and nested size legend.](../fig/VIZ_LEGEND-val-build.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val th = VizTheme.publication
  val entries = [
    {label = "Observed", color = Vector.sub (#palette th, 4), dash = [], isPatch = false, marker = MarkerCircle, tagId = 1},
    {label = "Model fit", color = Vector.sub (#palette th, 5), dash = [4.0, 3.0], isPatch = false, marker = MarkerNone, tagId = 2},
    {label = "95% band", color = Vector.sub (#palette th, 1), dash = [], isPatch = true, marker = MarkerNone, tagId = 3}
  ]
  val m = measure {book = book, theme = th, fontSizePt = 8.5, entries = entries}
  val legN = build {theme = th, origin = Geom2d.pt (12.0, 14.0), fontSizePt = 8.5, measured = m}
  val cbN = buildColorbar {
    book = book, theme = th,
    rect = {minX = 140.0, minY = 14.0, maxX = 154.0, maxY = 124.0},
    fontSizePt = 8.0,
    spec = {colorScale = VizScale.Sequential ColorPalette.viridis, minVal = 0.0, maxVal = 1.0, label = SOME "Score", orientation = Vertical}
  }
  val sz = buildSizeLegend {
    book = book, theme = th,
    origin = Geom2d.pt (235.0, 14.0),
    fontSizePt = 8.0,
    spec = {
      sizeScale = VizScale.AreaLinear, domain = (10.0, 100.0), radiusRangePt = (4.0, 18.0),
      values = [10.0, 50.0, 100.0], title = SOME "Weight",
      fillColor = Color.withAlpha 0.35 (Vector.sub (#palette th, 4)),
      strokeColor = Vector.sub (#palette th, 4)
    }
  }
in
  {
    widthPt = 360.0,
    heightPt = 142.0,
    background = SOME (#background th),
    root = Draw.Group [legN, cbN, #node sz]
  }
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-build.theme"></a>`theme` | `VizTheme.t` |  |
| <a name="fld-build.origin"></a>`origin` | `Geom2d.point` |  |
| <a name="fld-build.fontsizept"></a>`fontSizePt` | `real` |  |
| <a name="fld-build.measured"></a>`measured` | `measured` |  |

### <a name="val-buildcolorbar"></a>`buildColorbar`

```sml
val buildColorbar : {
  book : FontBook.t,
  theme : VizTheme.t,
  rect : Geom2d.box,
  fontSizePt : real,
  spec : colorbar_spec
} -> Draw.node
```

`buildColorbar cfg` renders a vertical or horizontal perceptual Oklab colorbar inside `#rect cfg` with Talbot-Lin-Hanrahan ticks.

![Vertical and horizontal perceptual Oklab colorbars for Sequential and Diverging ramps.](../fig/VIZ_LEGEND-val-buildcolorbar.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val th = VizTheme.publication
  val cb1 = buildColorbar {
    book = book, theme = th,
    rect = {minX = 24.0, minY = 20.0, maxX = 220.0, maxY = 34.0},
    fontSizePt = 8.0,
    spec = {colorScale = VizScale.Sequential ColorPalette.viridis, minVal = 0.0, maxVal = 100.0, label = SOME "Viridis (0..100)", orientation = Horizontal}
  }
  val cb2 = buildColorbar {
    book = book, theme = th,
    rect = {minX = 24.0, minY = 82.0, maxX = 220.0, maxY = 96.0},
    fontSizePt = 8.0,
    spec = {colorScale = VizScale.Diverging {cmap = ColorPalette.coolwarm, pivot = 0.0}, minVal = ~2.0, maxVal = 2.0, label = SOME "Diverging (pivot = 0)", orientation = Horizontal}
  }
  val cb3 = buildColorbar {
    book = book, theme = th,
    rect = {minX = 268.0, minY = 20.0, maxX = 282.0, maxY = 128.0},
    fontSizePt = 8.0,
    spec = {colorScale = VizScale.Sequential ColorPalette.plasma, minVal = 0.0, maxVal = 1.0, label = SOME "Plasma", orientation = Vertical}
  }
in
  {
    widthPt = 356.0,
    heightPt = 148.0,
    background = SOME (#background th),
    root = Draw.Group [cb1, cb2, cb3]
  }
end
```

</details>

**Example** `let val n = buildColorbar {book = FontBook.default (), theme = VizTheme.publication, rect = {minX = 0.0, minY = 0.0, maxX = 14.0, maxY = 100.0}, fontSizePt = 8.0, spec = {colorScale = VizScale.Sequential ColorPalette.viridis, minVal = 0.0, maxVal = 10.0, label = NONE, orientation = Vertical}} in case Draw.bounds n of Geom2d.Box _ => true | Geom2d.EmptyBox => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildcolorbar.book"></a>`book` | `FontBook.t` |  |
| <a name="fld-buildcolorbar.theme"></a>`theme` | `VizTheme.t` |  |
| <a name="fld-buildcolorbar.rect"></a>`rect` | `Geom2d.box` |  |
| <a name="fld-buildcolorbar.fontsizept"></a>`fontSizePt` | `real` |  |
| <a name="fld-buildcolorbar.spec"></a>`spec` | `colorbar_spec` |  |

### <a name="val-buildsizelegend"></a>`buildSizeLegend`

```sml
val buildSizeLegend : {
  book : FontBook.t,
  theme : VizTheme.t,
  origin : Geom2d.point,
  fontSizePt : real,
  spec : size_legend_spec
} -> {node : Draw.node, widthPt : real, heightPt : real}
```

`buildSizeLegend cfg` renders a nested bubble or node-size legend card at `#origin cfg`, returning its node and measured bounds.

**Example** `let val res = buildSizeLegend {book = FontBook.default (), theme = VizTheme.publication, origin = Geom2d.pt (0.0, 0.0), fontSizePt = 8.0, spec = {sizeScale = VizScale.AreaLinear, domain = (1.0, 100.0), radiusRangePt = (3.0, 15.0), values = [1.0, 25.0, 100.0], title = SOME "Size", fillColor = Color.fromRgb8 (140, 140, 140), strokeColor = Color.black}} in #widthPt res > 20.0 andalso #heightPt res > 20.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildsizelegend.book"></a>`book` | `FontBook.t` |  |
| <a name="fld-buildsizelegend.theme"></a>`theme` | `VizTheme.t` |  |
| <a name="fld-buildsizelegend.origin"></a>`origin` | `Geom2d.point` |  |
| <a name="fld-buildsizelegend.fontsizept"></a>`fontSizePt` | `real` |  |
| <a name="fld-buildsizelegend.spec"></a>`spec` | `size_legend_spec` |  |

### <a name="val-buildbinnedlegend"></a>`buildBinnedLegend`

```sml
val buildBinnedLegend : {
  book : FontBook.t,
  theme : VizTheme.t,
  origin : Geom2d.point,
  fontSizePt : real,
  spec : binned_legend_spec
} -> {node : Draw.node, widthPt : real, heightPt : real}
```

`buildBinnedLegend cfg` renders a classified interval-range swatch card at `#origin cfg`, returning its node and bounds.

Formats interior bins as `[lo, hi)` and the top bin as `[lo, hi]`, with an optional NoData swatch when `#noDataColor` is set.

![Classified choropleth swatch cards produced by buildBinnedLegend with half-open \[lo, hi) bounds and NoData swatches.](../fig/VIZ_LEGEND-val-buildbinnedlegend.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val th = VizTheme.publication
  val vir = Vector.tabulate (4, fn i =>
    ColorPalette.ramp ColorPalette.InterpOklab ColorPalette.viridis (Real.fromInt i / 3.0))
  val pls = Vector.tabulate (5, fn i =>
    ColorPalette.ramp ColorPalette.InterpOklab ColorPalette.plasma (Real.fromInt i / 4.0))
  val l1 = buildBinnedLegend {
    book = book, theme = th, origin = Geom2d.pt (16.0, 14.0), fontSizePt = 8.0,
    spec = {
      breaks = Vector.fromList [0.0, 12.5, 25.0, 50.0, 100.0],
      colors = vir,
      title = SOME "GDP / capita ($k)",
      noDataColor = SOME (Color.fromRgb8 (205, 210, 215)),
      noDataLabel = NONE,
      precision = SOME 1
    }
  }
  val l2 = buildBinnedLegend {
    book = book, theme = th, origin = Geom2d.pt (190.0, 14.0), fontSizePt = 8.0,
    spec = {
      breaks = Vector.fromList [0.0, 200.0, 500.0, 1000.0, 2000.0, 3500.0],
      colors = pls,
      title = SOME "Elevation (m)",
      noDataColor = SOME (Color.fromRgb8 (180, 185, 190)),
      noDataLabel = SOME "Water / Unmapped",
      precision = SOME 0
    }
  }
in
  {
    widthPt = 368.0,
    heightPt = 152.0,
    background = SOME (#background th),
    root = Draw.Group [#node l1, #node l2]
  }
end
```

</details>

**Example** `let val res = buildBinnedLegend {book = FontBook.default (), theme = VizTheme.publication, origin = Geom2d.pt (0.0, 0.0), fontSizePt = 8.0, spec = {breaks = Vector.fromList [0.0, 5.0, 10.0], colors = Vector.fromList [Color.fromRgb8 (0, 0, 255), Color.fromRgb8 (255, 0, 0)], title = SOME "Class", noDataColor = SOME (Color.fromRgb8 (128, 128, 128)), noDataLabel = SOME "Missing", precision = SOME 1}} in #widthPt res > 30.0 andalso #heightPt res > 30.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildbinnedlegend.book"></a>`book` | `FontBook.t` |  |
| <a name="fld-buildbinnedlegend.theme"></a>`theme` | `VizTheme.t` |  |
| <a name="fld-buildbinnedlegend.origin"></a>`origin` | `Geom2d.point` |  |
| <a name="fld-buildbinnedlegend.fontsizept"></a>`fontSizePt` | `real` |  |
| <a name="fld-buildbinnedlegend.spec"></a>`spec` | `binned_legend_spec` |  |

---

<sub>Generated by runedoc from lib/viz/viz\_legend\_sig.sml; do not edit.</sub>
