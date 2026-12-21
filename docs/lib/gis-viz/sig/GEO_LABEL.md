# signature GEO_LABEL

[Geospatial Visualization and Cartography](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_LABEL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/gis/viz/geo\_label\_sig.sml](../../../../lib/gis/viz/geo_label_sig.sml) |

## Synopsis

```sml
signature GEO_LABEL
structure GeoLabel :> GEO_LABEL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoLabel`](../str/GeoLabel.md) | Cartographic label placement: `polylabel` polygon anchors, curved path text via `DrawTextPath`, and greedy + simulated-annealing collision-free 2D label layout with soft text halos (docs/plans/lib/gis.md, M17). | [lib/gis/viz/geo\_label.sml](../../../../lib/gis/viz/geo_label.sml) |

Cartographic label placement: `polylabel` polygon anchors, curved
river/road/contour placement via [`DrawTextPath`](../../draw/str/DrawTextPath.md), and collision-free
greedy + simulated-annealing 2D layout with soft text halos.

## Contents

[Types](#types) &middot;
[Defaults](#defaults) &middot;
[Polygon anchors via polylabel](#polygon-anchors-via-polylabel) &middot;
[Collision-free 2D point label placement](#collision-free-2d-point-label-placement) &middot;
[Curved river, road, and contour labels](#curved-river-road-and-contour-labels)

## Interface

<pre>
signature GEO_LABEL =
sig
  type <a href="#type-label_style">label_style</a> = {
    <a href="#fld-label_style.fontsizept">fontSizePt</a> : real,
    <a href="#fld-label_style.color">color</a> : Color.t,
    <a href="#fld-label_style.halocolor">haloColor</a> : Color.t option,
    <a href="#fld-label_style.halowidthpt">haloWidthPt</a> : real,
    <a href="#fld-label_style.typeface">typeface</a> : FontBook.typeface_pair option,
    <a href="#fld-label_style.paddingpt">paddingPt</a> : real
  }
  type <a href="#type-point_label_req">point_label_req</a> = {
    <a href="#fld-point_label_req.text">text</a> : string,
    <a href="#fld-point_label_req.anchor">anchor</a> : Geom2d.point,
    <a href="#fld-point_label_req.priority">priority</a> : real,
    <a href="#fld-point_label_req.offsetpt">offsetPt</a> : real,
    <a href="#fld-point_label_req.style">style</a> : label_style option
  }
  type <a href="#type-placed_label">placed_label</a> = {
    <a href="#fld-placed_label.text">text</a> : string,
    <a href="#fld-placed_label.origin">origin</a> : Geom2d.point,
    <a href="#fld-placed_label.anchor">anchor</a> : Geom2d.point,
    <a href="#fld-placed_label.bbox">bbox</a> : Geom2d.box,
    <a href="#fld-placed_label.node">node</a> : Draw.node
  }
  type <a href="#type-layout_options">layout_options</a> = {
    <a href="#fld-layout_options.book">book</a> : FontBook.t,
    <a href="#fld-layout_options.theme">theme</a> : VizTheme.t,
    <a href="#fld-layout_options.defaultstyle">defaultStyle</a> : label_style,
    <a href="#fld-layout_options.bounds">bounds</a> : Geom2d.box option,
    <a href="#fld-layout_options.annealiterations">annealIterations</a> : int,
    <a href="#fld-layout_options.seed">seed</a> : Word64.word
  }
  val <a href="#val-defaultstyle">defaultStyle</a> : VizTheme.t -&gt; label_style
  val <a href="#val-defaultlayoutoptions">defaultLayoutOptions</a> : {
    <a href="#fld-defaultlayoutoptions.book">book</a> : FontBook.t,
    <a href="#fld-defaultlayoutoptions.theme">theme</a> : VizTheme.t
  } -&gt; layout_options
  val <a href="#val-polygonanchor">polygonAnchor</a> : {
    <a href="#fld-polygonanchor.tolerance">tolerance</a> : real,
    <a href="#fld-polygonanchor.geometry">geometry</a> : GeoGeom.t
  } -&gt; GeoGeom.coord option
  val <a href="#val-screenpolygonanchor">screenPolygonAnchor</a> : {
    <a href="#fld-screenpolygonanchor.tolerancept">tolerancePt</a> : real,
    <a href="#fld-screenpolygonanchor.exterior">exterior</a> : Geom2d.point vector,
    <a href="#fld-screenpolygonanchor.holes">holes</a> : Geom2d.point vector vector
  } -&gt; Geom2d.point option
  val <a href="#val-placelabels">placeLabels</a> : layout_options -&gt; point_label_req list -&gt; {
    <a href="#fld-placelabels.placed">placed</a> : placed_label list,
    <a href="#fld-placelabels.dropped">dropped</a> : point_label_req list,
    <a href="#fld-placelabels.node">node</a> : Draw.node
  }
  val <a href="#val-placealongpath">placeAlongPath</a> : {
    <a href="#fld-placealongpath.book">book</a> : FontBook.t,
    <a href="#fld-placealongpath.theme">theme</a> : VizTheme.t,
    <a href="#fld-placealongpath.path">path</a> : Geom2d.segment list,
    <a href="#fld-placealongpath.text">text</a> : string,
    <a href="#fld-placealongpath.style">style</a> : label_style,
    <a href="#fld-placealongpath.align">align</a> : FontLayout.align,
    <a href="#fld-placealongpath.normaloffsetpt">normalOffsetPt</a> : real,
    <a href="#fld-placealongpath.upright">upright</a> : bool
  } -&gt; Draw.node
  val <a href="#val-placealongpoints">placeAlongPoints</a> : {
    <a href="#fld-placealongpoints.book">book</a> : FontBook.t,
    <a href="#fld-placealongpoints.theme">theme</a> : VizTheme.t,
    <a href="#fld-placealongpoints.points">points</a> : Geom2d.point vector,
    <a href="#fld-placealongpoints.text">text</a> : string,
    <a href="#fld-placealongpoints.style">style</a> : label_style,
    <a href="#fld-placealongpoints.align">align</a> : FontLayout.align,
    <a href="#fld-placealongpoints.normaloffsetpt">normalOffsetPt</a> : real,
    <a href="#fld-placealongpoints.upright">upright</a> : bool
  } -&gt; Draw.node
  val <a href="#val-halonode">haloNode</a> : {
    <a href="#fld-halonode.halocolor">haloColor</a> : Color.t,
    <a href="#fld-halonode.halowidthpt">haloWidthPt</a> : real,
    <a href="#fld-halonode.node">node</a> : Draw.node
  } -&gt; Draw.node
end
</pre>

## Types

### <a name="type-label_style"></a>`label_style`

```sml
type label_style = {
  fontSizePt : real,
  color : Color.t,
  haloColor : Color.t option,
  haloWidthPt : real,
  typeface : FontBook.typeface_pair option,
  paddingPt : real
}
```

Styling and halo configuration for map labels.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-label_style.fontsizept"></a>`fontSizePt` | `real` |  |
| <a name="fld-label_style.color"></a>`color` | `Color.t` |  |
| <a name="fld-label_style.halocolor"></a>`haloColor` | `Color.t option` |  |
| <a name="fld-label_style.halowidthpt"></a>`haloWidthPt` | `real` |  |
| <a name="fld-label_style.typeface"></a>`typeface` | `FontBook.typeface_pair option` |  |
| <a name="fld-label_style.paddingpt"></a>`paddingPt` | `real` |  |

### <a name="type-point_label_req"></a>`point_label_req`

```sml
type point_label_req = {
  text : string,
  anchor : Geom2d.point,
  priority : real,
  offsetPt : real,
  style : label_style option
}
```

Input label request anchored at a 2D screen coordinate with priority.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-point_label_req.text"></a>`text` | `string` |  |
| <a name="fld-point_label_req.anchor"></a>`anchor` | `Geom2d.point` |  |
| <a name="fld-point_label_req.priority"></a>`priority` | `real` |  |
| <a name="fld-point_label_req.offsetpt"></a>`offsetPt` | `real` |  |
| <a name="fld-point_label_req.style"></a>`style` | `label_style option` |  |

### <a name="type-placed_label"></a>`placed_label`

```sml
type placed_label = {
  text : string,
  origin : Geom2d.point,
  anchor : Geom2d.point,
  bbox : Geom2d.box,
  node : Draw.node
}
```

A placed collision-free label with resolved origin, bounding box, and scene node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-placed_label.text"></a>`text` | `string` |  |
| <a name="fld-placed_label.origin"></a>`origin` | `Geom2d.point` |  |
| <a name="fld-placed_label.anchor"></a>`anchor` | `Geom2d.point` |  |
| <a name="fld-placed_label.bbox"></a>`bbox` | `Geom2d.box` |  |
| <a name="fld-placed_label.node"></a>`node` | `Draw.node` |  |

### <a name="type-layout_options"></a>`layout_options`

```sml
type layout_options = {
  book : FontBook.t,
  theme : VizTheme.t,
  defaultStyle : label_style,
  bounds : Geom2d.box option,
  annealIterations : int,
  seed : Word64.word
}
```

Configuration for deterministic greedy and simulated-annealing label layout.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layout_options.book"></a>`book` | `FontBook.t` |  |
| <a name="fld-layout_options.theme"></a>`theme` | `VizTheme.t` |  |
| <a name="fld-layout_options.defaultstyle"></a>`defaultStyle` | `label_style` |  |
| <a name="fld-layout_options.bounds"></a>`bounds` | `Geom2d.box option` |  |
| <a name="fld-layout_options.annealiterations"></a>`annealIterations` | `int` |  |
| <a name="fld-layout_options.seed"></a>`seed` | `Word64.word` |  |

## Defaults

### <a name="val-defaultstyle"></a>`defaultStyle`

```sml
val defaultStyle : VizTheme.t -> label_style
```

`defaultStyle theme` returns a legible label style with a soft surface halo derived from `theme`.

**Example** `#fontSizePt (defaultStyle VizTheme.publication) > 0.0`

### <a name="val-defaultlayoutoptions"></a>`defaultLayoutOptions`

```sml
val defaultLayoutOptions : {
  book : FontBook.t,
  theme : VizTheme.t
} -> layout_options
```

`defaultLayoutOptions cfg` returns standard deterministic layout options for `book` and `theme`.

**Example** `#annealIterations (defaultLayoutOptions {book = FontBook.default (), theme = VizTheme.publication}) > 0`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultlayoutoptions.book"></a>`book` | `FontBook.t` |  |
| <a name="fld-defaultlayoutoptions.theme"></a>`theme` | `VizTheme.t` |  |

## Polygon anchors via polylabel

### <a name="val-polygonanchor"></a>`polygonAnchor`

```sml
val polygonAnchor : {
  tolerance : real,
  geometry : GeoGeom.t
} -> GeoGeom.coord option
```

`polygonAnchor cfg` computes the pole-of-inaccessibility interior label anchor via [`GeoTopo.polylabel`](../../gis/sig/GEO_TOPO.md#val-polylabel).

Falls back to [`GeoTopo.pointOnSurface`](../../gis/sig/GEO_TOPO.md#val-pointonsurface) on zero-area rings; returns `NONE` on empty or non-areal geometries.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `tolerance <= 0.0` or non-finite.

![Comparison of polylabel interior anchors (polygonAnchor) vs bounding-box midpoints on concave polygons.](../fig/GEO_LABEL-val-polygonanchor.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val th = VizTheme.publication
  val cShape = Wkt.fromString "POLYGON ((20 20, 140 20, 140 50, 55 50, 55 110, 140 110, 140 140, 20 140, 20 20))"
  val lShape = Wkt.fromString "POLYGON ((175 20, 215 20, 215 110, 320 110, 320 140, 175 140, 175 20))"
  fun drawPoly (g, name) =
    let
      val anch = valOf (polygonAnchor {tolerance = 0.5, geometry = g})
      val ring =
        case #geom g of
          GeoGeom.Polygon (SOME {exterior, ...}) =>
            Vector.map GeoGeom.toGeom2dPoint exterior
        | _ => Vector.fromList []
      val bx = valOf (GeoGeom.envelope g)
      val mid = Geom2d.pt (0.5 * (#minX bx + #maxX bx), 0.5 * (#minY bx + #maxY bx))
      val apt = GeoGeom.toGeom2dPoint anch
      val polyN = Draw.FillAndStroke {
        contours = DrawPath.polygon ring,
        rule = Draw.NonZero,
        fill = Draw.Solid (Color.withAlpha 0.25 (Vector.sub (ColorPalette.okabeIto, 4))),
        style = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
        stroke = Draw.Solid (Vector.sub (ColorPalette.okabeIto, 4))
      }
      val midDot = Draw.Stroke {
        contours = DrawPath.circle (mid, 4.0),
        style = {widthPt = 1.4, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [2.0, 2.0], dashOffset = 0.0},
        paint = Draw.Solid (Vector.sub (ColorPalette.okabeIto, 5))
      }
      val anchDot = Draw.FillAndStroke {
        contours = DrawPath.circle (apt, 4.5),
        rule = Draw.NonZero,
        fill = Draw.Solid (Vector.sub (ColorPalette.okabeIto, 2)),
        style = {widthPt = 1.0, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [], dashOffset = 0.0},
        stroke = Draw.Solid Color.white
      }
      val para = FontLayout.layoutParagraph {
        book = book, typeface = #typeface th, sizePt = 8.0,
        maxWidthPt = NONE, lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } name
      val lbl = haloNode {
        haloColor = Color.white, haloWidthPt = 1.5,
        node = Draw.Paragraph {origin = Geom2d.pt (#x apt + 7.0, #y apt - 5.0), paragraph = para, paint = Draw.Solid Color.black}
      }
    in
      Draw.Group [polyN, midDot, anchDot, lbl]
    end
in
  {
    widthPt = 360.0,
    heightPt = 160.0,
    background = SOME Color.white,
    root = Draw.Group [drawPoly (cShape, "polylabel (C)"), drawPoly (lShape, "polylabel (L)")]
  }
end
```

</details>

**Example** `case polygonAnchor {tolerance = 0.01, geometry = Wkt.fromString "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))"} of SOME c => Real.abs (#x c - 2.0) < 0.05 | NONE => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polygonanchor.tolerance"></a>`tolerance` | `real` |  |
| <a name="fld-polygonanchor.geometry"></a>`geometry` | `GeoGeom.t` |  |

### <a name="val-screenpolygonanchor"></a>`screenPolygonAnchor`

```sml
val screenPolygonAnchor : {
  tolerancePt : real,
  exterior : Geom2d.point vector,
  holes : Geom2d.point vector vector
} -> Geom2d.point option
```

`screenPolygonAnchor cfg` computes the interior label anchor of a projected 2D screen polygon.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `tolerancePt <= 0.0` or non-finite.

**Example** `case screenPolygonAnchor {tolerancePt = 0.5, exterior = Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (100.0, 0.0), Geom2d.pt (100.0, 80.0), Geom2d.pt (0.0, 80.0)], holes = Vector.fromList []} of SOME p => Real.abs (#x p - 50.0) < 1.0 | NONE => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-screenpolygonanchor.tolerancept"></a>`tolerancePt` | `real` |  |
| <a name="fld-screenpolygonanchor.exterior"></a>`exterior` | `Geom2d.point vector` |  |
| <a name="fld-screenpolygonanchor.holes"></a>`holes` | `Geom2d.point vector vector` |  |

## Collision-free 2D point label placement

### <a name="val-placelabels"></a>`placeLabels`

```sml
val placeLabels : layout_options -> point_label_req list -> {
  placed : placed_label list,
  dropped : point_label_req list,
  node : Draw.node
}
```

`placeLabels opts reqs` places non-overlapping labels using priority greedy search plus simulated annealing.

All labels in `#placed` are guaranteed pairwise disjoint and wrapped with [`Draw.labelHalo`](../../draw/sig/DRAW.md#val-labelhalo) when configured.

![Collision-free simulated-annealing label layout for dense cluster points with soft halos.](../fig/GEO_LABEL-val-placelabels-collision-free.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val th = VizTheme.publication
  val opts = {
    book = book, theme = th,
    defaultStyle = defaultStyle th,
    bounds = SOME {minX = 12.0, minY = 12.0, maxX = 348.0, maxY = 148.0},
    annealIterations = 300,
    seed = 0w101
  }
  val pts = [
    ("London", 96.0, 56.0, 9.6),
    ("Paris", 112.0, 74.0, 11.2),
    ("Brussels", 118.0, 62.0, 2.1),
    ("Amsterdam", 122.0, 50.0, 2.4),
    ("Frankfurt", 148.0, 68.0, 2.3),
    ("Zurich", 142.0, 88.0, 1.4),
    ("Milan", 150.0, 102.0, 3.1),
    ("Madrid", 76.0, 116.0, 6.7),
    ("Barcelona", 104.0, 112.0, 5.6),
    ("Rome", 168.0, 118.0, 4.3),
    ("Berlin", 174.0, 54.0, 3.7),
    ("Prague", 180.0, 72.0, 1.3),
    ("Vienna", 192.0, 82.0, 1.9),
    ("Munich", 166.0, 84.0, 1.5),
    ("Warsaw", 216.0, 56.0, 1.8)
  ]
  val reqs = List.map (fn (nm, x, y, pr) =>
    {text = nm, anchor = Geom2d.pt (x, y), priority = pr, offsetPt = 4.0, style = NONE}) pts
  val res = placeLabels opts reqs
  val markers = List.map (fn (_, x, y, _) =>
    Draw.FillAndStroke {
      contours = DrawPath.circle (Geom2d.pt (x, y), 2.5),
      rule = Draw.NonZero,
      fill = Draw.Solid (Vector.sub (ColorPalette.okabeIto, 5)),
      style = {widthPt = 0.6, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [], dashOffset = 0.0},
      stroke = Draw.Solid Color.white
    }) pts
  val frame = Draw.Stroke {
    contours = DrawPath.rect {minX = 12.0, minY = 12.0, maxX = 348.0, maxY = 148.0},
    style = {widthPt = 0.8, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [], dashOffset = 0.0},
    paint = Draw.Solid (Color.fromRgb8 (190, 195, 200))
  }
in
  {
    widthPt = 360.0,
    heightPt = 160.0,
    background = SOME Color.white,
    root = Draw.Group (frame :: markers @ [#node res])
  }
end
```

</details>

![Side-by-side comparison of naive overlapping labels (left) vs placeLabels collision-free layout (right).](../fig/GEO_LABEL-val-placelabels-crowded-comparison.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val th = VizTheme.publication
  val st = defaultStyle th
  val cluster = [
    ("Alpha", 65.0, 62.0, 5.0),
    ("Beta", 68.0, 66.0, 4.0),
    ("Gamma", 73.0, 60.0, 3.0),
    ("Delta", 70.0, 70.0, 2.0),
    ("Epsilon", 82.0, 64.0, 1.0)
  ]
  fun mkDots xs = List.map (fn (_, x, y, _) =>
    Draw.Fill {contours = DrawPath.circle (Geom2d.pt (x, y), 2.2), rule = Draw.NonZero, paint = Draw.Solid (Vector.sub (ColorPalette.okabeIto, 5))}) xs
  val naive = List.map (fn (nm, x, y, _) =>
    let
      val p = FontLayout.layoutParagraph {
        book = book, typeface = #typeface th, sizePt = 8.0,
        maxWidthPt = NONE, lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } nm
    in
      Draw.Paragraph {origin = Geom2d.pt (x + 3.0, y - 4.0), paragraph = p, paint = Draw.Solid Color.black}
    end) cluster
  val opts = {
    book = book, theme = th, defaultStyle = st,
    bounds = SOME {minX = 8.0, minY = 18.0, maxX = 168.0, maxY = 122.0},
    annealIterations = 240, seed = 0w42
  }
  val placed = placeLabels opts (List.map (fn (nm, x, y, pr) =>
    {text = nm, anchor = Geom2d.pt (x, y), priority = pr, offsetPt = 3.5, style = NONE}) cluster)
  val pLeft = VizFigure.fromScene {
    widthPt = 176.0, heightPt = 132.0, background = SOME Color.white,
    root = Draw.Group (mkDots cluster @ naive)
  }
  val pRight = VizFigure.fromScene {
    widthPt = 176.0, heightPt = 132.0, background = SOME Color.white,
    root = Draw.Group (mkDots cluster @ [#node placed])
  }
in
  VizFigure.toDraw book (VizFigure.withTitle "Naive Overlap vs. Collision-Free GeoLabel" (VizFigure.row 8.0 [VizFigure.single pLeft, VizFigure.single pRight]))
end
```

</details>

**Example** `let val opts = defaultLayoutOptions {book = FontBook.default (), theme = VizTheme.publication} val res = placeLabels opts [{text = "Alpha", anchor = Geom2d.pt (50.0, 50.0), priority = 2.0, offsetPt = 3.0, style = NONE}, {text = "Beta", anchor = Geom2d.pt (52.0, 50.0), priority = 1.0, offsetPt = 3.0, style = NONE}] in List.length (#placed res) >= 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-placelabels.placed"></a>`placed` | `placed_label list` |  |
| <a name="fld-placelabels.dropped"></a>`dropped` | `point_label_req list` |  |
| <a name="fld-placelabels.node"></a>`node` | `Draw.node` |  |

## Curved river, road, and contour labels

### <a name="val-placealongpath"></a>`placeAlongPath`

```sml
val placeAlongPath : {
  book : FontBook.t,
  theme : VizTheme.t,
  path : Geom2d.segment list,
  text : string,
  style : label_style,
  align : FontLayout.align,
  normalOffsetPt : real,
  upright : bool
} -> Draw.node
```

`placeAlongPath cfg` lays out `text` along curved `path` via [`DrawTextPath`](../../draw/str/DrawTextPath.md) with optional [`Draw.labelHalo`](../../draw/sig/DRAW.md#val-labelhalo).

![Curved river and topographic contour labels placed along smooth splines via placeAlongPath.](../fig/GEO_LABEL-val-placealongpath.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val th = VizTheme.publication
  val stRiver = {
    fontSizePt = 9.0,
    color = Color.fromRgb8 (20, 75, 130),
    haloColor = SOME (Color.withAlpha 0.9 Color.white),
    haloWidthPt = 1.6,
    typeface = SOME (#typeface th),
    paddingPt = 1.0
  }
  val stContour = {
    fontSizePt = 7.5,
    color = Color.fromRgb8 (115, 75, 40),
    haloColor = SOME (Color.withAlpha 0.9 Color.white),
    haloWidthPt = 1.4,
    typeface = SOME (#typeface th),
    paddingPt = 1.0
  }
  val riverSegs = [
    Geom2d.SegCubic (Geom2d.pt (24.0, 96.0), Geom2d.pt (110.0, 32.0), Geom2d.pt (220.0, 128.0), Geom2d.pt (336.0, 52.0))
  ]
  val contourSegs = [
    Geom2d.SegCubic (Geom2d.pt (30.0, 134.0), Geom2d.pt (130.0, 108.0), Geom2d.pt (230.0, 146.0), Geom2d.pt (330.0, 114.0))
  ]
  val riverStroke = Draw.Stroke {
    contours = [riverSegs],
    style = {widthPt = 2.0, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
    paint = Draw.Solid (Color.fromRgb8 (110, 175, 225))
  }
  val contourStroke = Draw.Stroke {
    contours = [contourSegs],
    style = {widthPt = 0.9, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [4.0, 2.5], dashOffset = 0.0},
    paint = Draw.Solid (Color.fromRgb8 (165, 130, 95))
  }
  val rLbl = placeAlongPath {
    book = book, theme = th, path = riverSegs, text = "Danube River",
    style = stRiver, align = FontLayout.AlignCenter, normalOffsetPt = 5.0, upright = true
  }
  val cLbl = placeAlongPath {
    book = book, theme = th, path = contourSegs, text = "1200 m Contour",
    style = stContour, align = FontLayout.AlignCenter, normalOffsetPt = 4.0, upright = true
  }
in
  {
    widthPt = 360.0,
    heightPt = 164.0,
    background = SOME Color.white,
    root = Draw.Group [riverStroke, contourStroke, rLbl, cLbl]
  }
end
```

</details>

**Example** `let val b = FontBook.default () val th = VizTheme.publication val nd = placeAlongPath {book = b, theme = th, path = [Geom2d.SegLine (Geom2d.pt (0.0, 30.0), Geom2d.pt (120.0, 30.0))], text = "Danube", style = defaultStyle th, align = FontLayout.AlignCenter, normalOffsetPt = 2.0, upright = true} in case Draw.bounds nd of Geom2d.Box _ => true | Geom2d.EmptyBox => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-placealongpath.book"></a>`book` | `FontBook.t` |  |
| <a name="fld-placealongpath.theme"></a>`theme` | `VizTheme.t` |  |
| <a name="fld-placealongpath.path"></a>`path` | `Geom2d.segment list` |  |
| <a name="fld-placealongpath.text"></a>`text` | `string` |  |
| <a name="fld-placealongpath.style"></a>`style` | `label_style` |  |
| <a name="fld-placealongpath.align"></a>`align` | `FontLayout.align` |  |
| <a name="fld-placealongpath.normaloffsetpt"></a>`normalOffsetPt` | `real` |  |
| <a name="fld-placealongpath.upright"></a>`upright` | `bool` |  |

### <a name="val-placealongpoints"></a>`placeAlongPoints`

```sml
val placeAlongPoints : {
  book : FontBook.t,
  theme : VizTheme.t,
  points : Geom2d.point vector,
  text : string,
  style : label_style,
  align : FontLayout.align,
  normalOffsetPt : real,
  upright : bool
} -> Draw.node
```

`placeAlongPoints cfg` lays out `text` along a projected polyline `points` with optional [`Draw.labelHalo`](../../draw/sig/DRAW.md#val-labelhalo).

**Example** `let val b = FontBook.default () val th = VizTheme.publication val nd = placeAlongPoints {book = b, theme = th, points = Vector.fromList [Geom2d.pt (0.0, 20.0), Geom2d.pt (60.0, 25.0), Geom2d.pt (120.0, 20.0)], text = "Rhine", style = defaultStyle th, align = FontLayout.AlignCenter, normalOffsetPt = 2.0, upright = true} in case Draw.bounds nd of Geom2d.Box _ => true | Geom2d.EmptyBox => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-placealongpoints.book"></a>`book` | `FontBook.t` |  |
| <a name="fld-placealongpoints.theme"></a>`theme` | `VizTheme.t` |  |
| <a name="fld-placealongpoints.points"></a>`points` | `Geom2d.point vector` |  |
| <a name="fld-placealongpoints.text"></a>`text` | `string` |  |
| <a name="fld-placealongpoints.style"></a>`style` | `label_style` |  |
| <a name="fld-placealongpoints.align"></a>`align` | `FontLayout.align` |  |
| <a name="fld-placealongpoints.normaloffsetpt"></a>`normalOffsetPt` | `real` |  |
| <a name="fld-placealongpoints.upright"></a>`upright` | `bool` |  |

### <a name="val-halonode"></a>`haloNode`

```sml
val haloNode : {
  haloColor : Color.t,
  haloWidthPt : real,
  node : Draw.node
} -> Draw.node
```

`haloNode cfg` wraps `node` with a soft background outline halo using [`Draw.labelHalo`](../../draw/sig/DRAW.md#val-labelhalo).

![Soft text halos (haloNode) preserving label legibility over dark and patterned map fills.](../fig/GEO_LABEL-val-halonode.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val th = VizTheme.publication
  val bg1 = Draw.Fill {
    contours = DrawPath.rect {minX = 16.0, minY = 16.0, maxX = 172.0, maxY = 104.0},
    rule = Draw.NonZero,
    paint = Draw.Solid (Color.fromRgb8 (38, 72, 108))
  }
  val bg2 = Draw.Fill {
    contours = DrawPath.rect {minX = 188.0, minY = 16.0, maxX = 344.0, maxY = 104.0},
    rule = Draw.NonZero,
    paint = Draw.Solid (Color.fromRgb8 (190, 95, 55))
  }
  fun mkText (x, y, s) =
    let
      val p = FontLayout.layoutParagraph {
        book = book, typeface = #typeface th, sizePt = 11.0,
        maxWidthPt = NONE, lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } s
    in
      Draw.Paragraph {origin = Geom2d.pt (x, y), paragraph = p, paint = Draw.Solid Color.black}
    end
  val plain = mkText (42.0, 52.0, "No Halo Label")
  val haloed = haloNode {
    haloColor = Color.withAlpha 0.92 Color.white,
    haloWidthPt = 2.2,
    node = mkText (210.0, 52.0, "Soft Halo Label")
  }
in
  {
    widthPt = 360.0,
    heightPt = 120.0,
    background = SOME Color.white,
    root = Draw.Group [bg1, bg2, plain, haloed]
  }
end
```

</details>

**Example** `case haloNode {haloColor = Color.white, haloWidthPt = 1.5, node = Draw.Fill {contours = DrawPath.rect {minX = 0.0, minY = 0.0, maxX = 8.0, maxY = 8.0}, rule = Draw.NonZero, paint = Draw.Solid Color.black}} of Draw.Group _ => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-halonode.halocolor"></a>`haloColor` | `Color.t` |  |
| <a name="fld-halonode.halowidthpt"></a>`haloWidthPt` | `real` |  |
| <a name="fld-halonode.node"></a>`node` | `Draw.node` |  |

## See also

`GEO_TOPO`, `DRAW_TEXT_PATH`, `DRAW`, [`GEO_WORLD`](../sig/GEO_WORLD.md)

---

<sub>Generated by runedoc from lib/gis/viz/geo\_label\_sig.sml; do not edit.</sub>
