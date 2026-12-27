# signature VIZ_FIGURE

[Visualization Primitives](../README.md) &rsaquo; Graphics &rsaquo; **VIZ_FIGURE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/viz/viz\_figure\_sig.sml](../../../../lib/viz/viz_figure_sig.sml) |

## Synopsis

```sml
signature VIZ_FIGURE
structure VizFigure :> VIZ_FIGURE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`VizFigure`](../str/VizFigure.md) |  | [lib/viz/viz\_figure.sml](../../../../lib/viz/viz_figure.sml) |

Heterogeneous multi-panel figure layout composing any renderable panels
into grids, rows, columns, insets, and titled compositions with shared
coordinate viewports and extensible payloads.

## Contents

[Types](#types) &middot;
[Panel &amp; figure constructors](#panel--figure-constructors) &middot;
[Compilation and output](#compilation-and-output)

## Interface

<pre>
signature VIZ_FIGURE =
sig
  type <a href="#type-panel_payload">panel_payload</a> = exn
  type <a href="#type-panel">panel</a>
  type <a href="#type-t">t</a>
  type <a href="#type-compiled_panel">compiled_panel</a> = {
    <a href="#fld-compiled_panel.panelid">panelId</a> : int,
    <a href="#fld-compiled_panel.screenrectpt">screenRectPt</a> : Geom2d.box,
    <a href="#fld-compiled_panel.payload">payload</a> : panel_payload option
  }
  type <a href="#type-compiled">compiled</a> = {
    <a href="#fld-compiled.scene">scene</a> : Draw.scene,
    <a href="#fld-compiled.panels">panels</a> : compiled_panel vector
  }
  val <a href="#val-makepanel">makePanel</a> : {
    <a href="#fld-makepanel.sizept">sizePt</a> : real * real,
    <a href="#fld-makepanel.render">render</a> : FontBook.t -&gt; {
      panelId : int,
      nextTag : int,
      overrideSizePt : (real * real) option
    } -&gt; {
      scene : Draw.scene,
      nextTag : int,
      payload : panel_payload option
    }
  } -&gt; panel
  val <a href="#val-fromscene">fromScene</a> : Draw.scene -&gt; panel
  val <a href="#val-single">single</a> : panel -&gt; t
  val <a href="#val-grid">grid</a> : {<a href="#fld-grid.rows">rows</a> : int, <a href="#fld-grid.cols">cols</a> : int, <a href="#fld-grid.gappt">gapPt</a> : real} -&gt; t list -&gt; t
  val <a href="#val-row">row</a> : real -&gt; t list -&gt; t
  val <a href="#val-col">col</a> : real -&gt; t list -&gt; t
  val <a href="#val-inset">inset</a> : {<a href="#fld-inset.parent">parent</a> : t, <a href="#fld-inset.overlay">overlay</a> : panel, <a href="#fld-inset.rectfrac">rectFrac</a> : Geom2d.box} -&gt; t
  val <a href="#val-withtitle">withTitle</a> : string -&gt; t -&gt; t
  val <a href="#val-withtheme">withTheme</a> : VizTheme.t -&gt; t -&gt; t
  val <a href="#val-compile">compile</a> : FontBook.t -&gt; t -&gt; compiled
  val <a href="#val-todraw">toDraw</a> : FontBook.t -&gt; t -&gt; Draw.scene
  val <a href="#val-toimage">toImage</a> : FontBook.t * VizText.image_options -&gt; t -&gt; Image.t
end
</pre>

## Types

### <a name="type-panel_payload"></a>`panel_payload`

```sml
type panel_payload = exn
```

Extensible SML '97 payload type carried by compiled panels for domain-specific picking and coordinate views.

### <a name="type-panel"></a>`panel`

```sml
type panel
```

Renderable rectangular panel producing a [`Draw.scene`](../../draw/sig/DRAW.md#type-scene) and optional [`panel_payload`](#type-panel_payload).

### <a name="type-t"></a>`t`

```sml
type t
```

Composable single-panel or multi-panel figure layout tree.

### <a name="type-compiled_panel"></a>`compiled_panel`

```sml
type compiled_panel = {
  panelId : int,
  screenRectPt : Geom2d.box,
  payload : panel_payload option
}
```

Resolved screen rectangle and optional domain payload of one compiled panel.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compiled_panel.panelid"></a>`panelId` | `int` |  |
| <a name="fld-compiled_panel.screenrectpt"></a>`screenRectPt` | `Geom2d.box` |  |
| <a name="fld-compiled_panel.payload"></a>`payload` | `panel_payload option` |  |

### <a name="type-compiled"></a>`compiled`

```sml
type compiled = {
  scene : Draw.scene,
  panels : compiled_panel vector
}
```

Compiled figure pairing the combined [`Draw.scene`](../../draw/sig/DRAW.md#type-scene) with all resolved panel records.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compiled.scene"></a>`scene` | `Draw.scene` |  |
| <a name="fld-compiled.panels"></a>`panels` | `compiled_panel vector` |  |

## Panel &amp; figure constructors

### <a name="val-makepanel"></a>`makePanel`

```sml
val makePanel : {
  sizePt : real * real,
  render : FontBook.t -> {
    panelId : int,
    nextTag : int,
    overrideSizePt : (real * real) option
  } -> {
    scene : Draw.scene,
    nextTag : int,
    payload : panel_payload option
  }
} -> panel
```

`makePanel cfg` constructs a [`panel`](#type-panel) from nominal `#sizePt cfg` and stateful `#render cfg` callback.

**Example** `let val p = makePanel {sizePt = (100.0, 80.0), render = fn _ => fn {nextTag, ...} => {scene = {widthPt = 100.0, heightPt = 80.0, background = SOME Color.white, root = Draw.Empty}, nextTag = nextTag, payload = NONE}} val c = compile (FontBook.default ()) (single p) in Vector.length (#panels c) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makepanel.sizept"></a>`sizePt` | `real * real` |  |
| <a name="fld-makepanel.render"></a>`render` | `FontBook.t -> { panelId : int, nextTag : int, overrideSizePt : (real * real) option } -> { scene : Draw.scene, nextTag : int, payload : panel_payload option }` |  |

### <a name="val-fromscene"></a>`fromScene`

```sml
val fromScene : Draw.scene -> panel
```

`fromScene sc` lifts a static [`Draw.scene`](../../draw/sig/DRAW.md#type-scene) into a [`panel`](#type-panel), scaling proportionally if resized by an inset.

**Example** `let val p = fromScene {widthPt = 120.0, heightPt = 80.0, background = SOME Color.white, root = Draw.Empty} val sc = toDraw (FontBook.default ()) (single p) in Real.== (#widthPt sc, 120.0) end`

### <a name="val-single"></a>`single`

```sml
val single : panel -> t
```

`single p` lifts panel `p` into a single-panel figure.

![Heterogeneous 2-panel row with withTitle and an inset overlay composed from fromScene panels.](../fig/VIZ_FIGURE-val-single.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val mkCard = fn (w, h, col) => fromScene {
    widthPt = w, heightPt = h, background = SOME Color.white,
    root = Draw.FillAndStroke {
      contours = DrawPath.roundedRect ({minX = 4.0, minY = 4.0, maxX = w - 4.0, maxY = h - 4.0}, 5.0, 5.0),
      rule = Draw.NonZero,
      fill = Draw.Solid (Color.withAlpha 0.16 col),
      style = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
      stroke = Draw.Solid col
    }
  }
  val mainFig = inset {
    parent = single (mkCard (180.0, 120.0, Vector.sub (ColorPalette.okabeIto, 4))),
    overlay = mkCard (64.0, 44.0, Vector.sub (ColorPalette.okabeIto, 5)),
    rectFrac = {minX = 0.56, minY = 0.12, maxX = 0.92, maxY = 0.50}
  }
  val sideFig = single (mkCard (150.0, 120.0, Vector.sub (ColorPalette.okabeIto, 2)))
in
  toDraw book (withTitle "Heterogeneous VizFigure Composition" (row 10.0 [mainFig, sideFig]))
end
```

</details>

### <a name="val-grid"></a>`grid`

```sml
val grid : {rows : int, cols : int, gapPt : real} -> t list -> t
```

`grid cfg figs` arranges `figs` row-major in a `#rows cfg` by `#cols cfg` grid separated by `#gapPt cfg`.

![2 x 2 heterogeneous VizFigure.grid composition styled with withTheme and withTitle.](../fig/VIZ_FIGURE-val-grid.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val pal = #palette VizTheme.publication
  fun mkPanel (idx, lbl) =
    let
      val col = Vector.sub (pal, idx mod Vector.length pal)
      val w = 156.0
      val h = 92.0
      val box = Draw.FillAndStroke {
        contours = DrawPath.roundedRect ({minX = 4.0, minY = 4.0, maxX = w - 4.0, maxY = h - 4.0}, 5.0, 5.0),
        rule = Draw.NonZero,
        fill = Draw.Solid (Color.withAlpha 0.14 col),
        style = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
        stroke = Draw.Solid col
      }
      val para = FontLayout.layoutParagraph {
        book = book, typeface = #typeface VizTheme.publication, sizePt = 9.0,
        maxWidthPt = NONE, lineHeightFactor = 1.15, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
      } lbl
      val txt = Draw.Paragraph {
        origin = Geom2d.pt (0.5 * (w - #widthPt para), 0.5 * (h - #heightPt para)),
        paragraph = para,
        paint = Draw.Solid Color.black
      }
    in
      single (fromScene {widthPt = w, heightPt = h, background = SOME Color.white, root = Draw.Group [box, txt]})
    end
in
  toDraw book
    (withTheme VizTheme.publication
      (withTitle "2 x 2 Heterogeneous VizFigure Grid"
        (grid {rows = 2, cols = 2, gapPt = 10.0} [
          mkPanel (4, "Panel A (Scatter)"),
          mkPanel (0, "Panel B (Layered)"),
          mkPanel (2, "Panel C (Matrix)"),
          mkPanel (5, "Panel D (3D)")
        ])))
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-grid.rows"></a>`rows` | `int` |  |
| <a name="fld-grid.cols"></a>`cols` | `int` |  |
| <a name="fld-grid.gappt"></a>`gapPt` | `real` |  |

### <a name="val-row"></a>`row`

```sml
val row : real -> t list -> t
```

`row gapPt figs` arranges `figs` horizontally in a single row separated by `gapPt`.

### <a name="val-col"></a>`col`

```sml
val col : real -> t list -> t
```

`col gapPt figs` arranges `figs` vertically in a single column separated by `gapPt`.

### <a name="val-inset"></a>`inset`

```sml
val inset : {parent : t, overlay : panel, rectFrac : Geom2d.box} -> t
```

`inset cfg` overlays `#overlay cfg` onto `#parent cfg` inside normalized fraction rectangle `#rectFrac cfg` in `[0, 1]^2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inset.parent"></a>`parent` | `t` |  |
| <a name="fld-inset.overlay"></a>`overlay` | `panel` |  |
| <a name="fld-inset.rectfrac"></a>`rectFrac` | `Geom2d.box` |  |

### <a name="val-withtitle"></a>`withTitle`

```sml
val withTitle : string -> t -> t
```

`withTitle title fig` places centered prose or LaTeX math header `title` above `fig`.

### <a name="val-withtheme"></a>`withTheme`

```sml
val withTheme : VizTheme.t -> t -> t
```

`withTheme th fig` sets base theme `th` for title typography and container background of `fig`.

## Compilation and output

### <a name="val-compile"></a>`compile`

```sml
val compile : FontBook.t -> t -> compiled
```

`compile book fig` lays out `fig`, invokes all panel renderers, and returns the combined scene and panel bounds.

**Example** `let val p = fromScene {widthPt = 80.0, heightPt = 60.0, background = SOME Color.white, root = Draw.Empty} val c = compile (FontBook.default ()) (row 8.0 [single p, single p]) in Vector.length (#panels c) = 2 andalso Real.== (#widthPt (#scene c), 168.0) end`

### <a name="val-todraw"></a>`toDraw`

```sml
val toDraw : FontBook.t -> t -> Draw.scene
```

`toDraw book fig` compiles `fig` and returns its combined [`Draw.scene`](../../draw/sig/DRAW.md#type-scene).

### <a name="val-toimage"></a>`toImage`

```sml
val toImage : FontBook.t * VizText.image_options -> t -> Image.t
```

`toImage (book, opts) fig` compiles `fig` and rasterizes it using `opts` into a pure native [`Image.t`](../../image/sig/IMAGE.md#type-t).

**Raises** [`DrawRaster.RasterLimitError`](../../draw/sig/DRAW_RASTER.md#exn-rasterlimiterror) if `#dpi opts <= 0.0`, `#supersample opts < 1`, or dimensions exceed raster limits.

---

<sub>Generated by runedoc from lib/viz/viz\_figure\_sig.sml; do not edit.</sub>
