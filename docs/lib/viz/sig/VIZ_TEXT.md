# signature VIZ_TEXT

[Visualization Primitives](../README.md) &rsaquo; Graphics &rsaquo; **VIZ_TEXT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/viz/viz\_text\_sig.sml](../../../../lib/viz/viz_text_sig.sml) |

## Synopsis

```sml
signature VIZ_TEXT
structure VizText :> VIZ_TEXT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`VizText`](../str/VizText.md) | Shared visualization text layout, anchored drawing, legend positions, halos, and raster export options (docs/plans/lib/lib-refactor4.md, D11, M7). | [lib/viz/viz\_text.sml](../../../../lib/viz/viz_text.sml) |

Shared visualization text layout, legend positions, halos, and raster
export options across `viz`, `plot`, `graphviz`, and `gis/viz`.

**Equivalents** D3 `d3-text` / legend positioning; Matplotlib [`Text`](../../basis/str/Text.md) / `patheffects.withStroke`; ggplot2 `element_text`.

## Contents

[Types](#types) &middot;
[Defaults and helpers](#defaults-and-helpers)

## Interface

<pre>
signature VIZ_TEXT =
sig
  datatype <a href="#type-legend_pos">legend_pos</a> =
      <a href="#con-legendauto">LegendAuto</a>
    | <a href="#con-legendnone">LegendNone</a>
    | <a href="#con-legendtopright">LegendTopRight</a>
    | <a href="#con-legendtopleft">LegendTopLeft</a>
    | <a href="#con-legendbottomright">LegendBottomRight</a>
    | <a href="#con-legendbottomleft">LegendBottomLeft</a>
    | <a href="#con-legendoutsideright">LegendOutsideRight</a>
    | <a href="#con-legendoutsidebottom">LegendOutsideBottom</a>
  type <a href="#type-image_options">image_options</a> = {
    <a href="#fld-image_options.dpi">dpi</a> : real,
    <a href="#fld-image_options.supersample">supersample</a> : int
  }
  val <a href="#val-defaultimageoptions">defaultImageOptions</a> : image_options
  val <a href="#val-layouttext">layoutText</a> : {
    <a href="#fld-layouttext.book">book</a> : FontBook.t,
    <a href="#fld-layouttext.theme">theme</a> : VizTheme.t,
    <a href="#fld-layouttext.sizept">sizePt</a> : real,
    <a href="#fld-layouttext.maxwidthpt">maxWidthPt</a> : real option,
    <a href="#fld-layouttext.align">align</a> : FontLayout.align,
    <a href="#fld-layouttext.tabularnums">tabularNums</a> : bool
  } -&gt; string -&gt; FontLayout.paragraph
  val <a href="#val-drawtext">drawText</a> : {
    <a href="#fld-drawtext.book">book</a> : FontBook.t,
    <a href="#fld-drawtext.theme">theme</a> : VizTheme.t,
    <a href="#fld-drawtext.sizept">sizePt</a> : real,
    <a href="#fld-drawtext.color">color</a> : Color.t,
    <a href="#fld-drawtext.origin">origin</a> : Geom2d.point,
    <a href="#fld-drawtext.anchorx">anchorX</a> : real,
    <a href="#fld-drawtext.anchory">anchorY</a> : real,
    <a href="#fld-drawtext.maxwidthpt">maxWidthPt</a> : real option,
    <a href="#fld-drawtext.align">align</a> : FontLayout.align,
    <a href="#fld-drawtext.tabularnums">tabularNums</a> : bool
  } -&gt; string -&gt; Draw.node
  val <a href="#val-halonode">haloNode</a> : {<a href="#fld-halonode.halocolor">haloColor</a> : Color.t, <a href="#fld-halonode.halowidthpt">haloWidthPt</a> : real, <a href="#fld-halonode.node">node</a> : Draw.node} -&gt; Draw.node
end
</pre>

## Types

### <a name="type-legend_pos"></a>`legend_pos`

```sml
datatype legend_pos =
    LegendAuto
  | LegendNone
  | LegendTopRight
  | LegendTopLeft
  | LegendBottomRight
  | LegendBottomLeft
  | LegendOutsideRight
  | LegendOutsideBottom
```

Canonical legend placement position shared by `Plot`, `GraphViz`, and `GeoMap`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-legendauto"></a>`LegendAuto` |  | Automatic legend placement choosing inside or outside margin based on crowding. |
| <a name="con-legendnone"></a>`LegendNone` |  | Suppresses legend rendering even when legend entries are present. |
| <a name="con-legendtopright"></a>`LegendTopRight` |  | Inside upper-right corner of the panel or viewport. |
| <a name="con-legendtopleft"></a>`LegendTopLeft` |  | Inside upper-left corner of the panel or viewport. |
| <a name="con-legendbottomright"></a>`LegendBottomRight` |  | Inside lower-right corner of the panel or viewport. |
| <a name="con-legendbottomleft"></a>`LegendBottomLeft` |  | Inside lower-left corner of the panel or viewport. |
| <a name="con-legendoutsideright"></a>`LegendOutsideRight` |  | Outside to the right of the viewport in reserved margin space. |
| <a name="con-legendoutsidebottom"></a>`LegendOutsideBottom` |  | Outside below the viewport in reserved margin space. |

### <a name="type-image_options"></a>`image_options`

```sml
type image_options = {
  dpi : real,
  supersample : int
}
```

Standard raster export configuration shared across all visualization libraries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-image_options.dpi"></a>`dpi` | `real` | Output resolution in dots per inch (must be finite and positive). |
| <a name="fld-image_options.supersample"></a>`supersample` | `int` | Spatial supersampling factor (`>= 1`; `1` disables supersampling). |

## Defaults and helpers

### <a name="val-defaultimageoptions"></a>`defaultImageOptions`

```sml
val defaultImageOptions : image_options
```

Default raster export options (`dpi = 144.0`, `supersample = 1`).

**Example** `Real.== (#dpi defaultImageOptions, 144.0) andalso #supersample defaultImageOptions = 1`

### <a name="val-layouttext"></a>`layoutText`

```sml
val layoutText : {
  book : FontBook.t,
  theme : VizTheme.t,
  sizePt : real,
  maxWidthPt : real option,
  align : FontLayout.align,
  tabularNums : bool
} -> string -> FontLayout.paragraph
```

`layoutText cfg text` shapes single-line or wrapped `text` using [`FontLayout`](../../font/str/FontLayout.md) under `theme`.

Supports inline `$...$` LaTeX math via [`FontLayout.layoutMixedMath`](../../font/sig/FONT_LAYOUT.md#val-layoutmixedmath) with plain-prose fallback.

**Example** `let val p = layoutText {book = FontBook.default (), theme = VizTheme.publication, sizePt = 10.0, maxWidthPt = NONE, align = FontLayout.AlignLeft, tabularNums = true} "Hello" in #widthPt p > 0.0 andalso #heightPt p > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layouttext.book"></a>`book` | `FontBook.t` |  |
| <a name="fld-layouttext.theme"></a>`theme` | `VizTheme.t` |  |
| <a name="fld-layouttext.sizept"></a>`sizePt` | `real` |  |
| <a name="fld-layouttext.maxwidthpt"></a>`maxWidthPt` | `real option` |  |
| <a name="fld-layouttext.align"></a>`align` | `FontLayout.align` |  |
| <a name="fld-layouttext.tabularnums"></a>`tabularNums` | `bool` |  |

### <a name="val-drawtext"></a>`drawText`

```sml
val drawText : {
  book : FontBook.t,
  theme : VizTheme.t,
  sizePt : real,
  color : Color.t,
  origin : Geom2d.point,
  anchorX : real,
  anchorY : real,
  maxWidthPt : real option,
  align : FontLayout.align,
  tabularNums : bool
} -> string -> Draw.node
```

`drawText cfg text` shapes and builds a positioned [`Draw.node`](../../draw/sig/DRAW.md#type-node) anchored at `origin`.

Shifts origin by `(-anchorX * width, -anchorY * height)` where `0.0` is left/top, `0.5` is center, and `1.0` is right/bottom.

**Example** `let val n = drawText {book = FontBook.default (), theme = VizTheme.publication, sizePt = 10.0, color = Color.black, origin = Geom2d.pt (50.0, 40.0), anchorX = 0.5, anchorY = 0.5, maxWidthPt = NONE, align = FontLayout.AlignCenter, tabularNums = true} "Label" in case Draw.bounds n of Geom2d.Box _ => true | Geom2d.EmptyBox => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-drawtext.book"></a>`book` | `FontBook.t` |  |
| <a name="fld-drawtext.theme"></a>`theme` | `VizTheme.t` |  |
| <a name="fld-drawtext.sizept"></a>`sizePt` | `real` |  |
| <a name="fld-drawtext.color"></a>`color` | `Color.t` |  |
| <a name="fld-drawtext.origin"></a>`origin` | `Geom2d.point` |  |
| <a name="fld-drawtext.anchorx"></a>`anchorX` | `real` |  |
| <a name="fld-drawtext.anchory"></a>`anchorY` | `real` |  |
| <a name="fld-drawtext.maxwidthpt"></a>`maxWidthPt` | `real option` |  |
| <a name="fld-drawtext.align"></a>`align` | `FontLayout.align` |  |
| <a name="fld-drawtext.tabularnums"></a>`tabularNums` | `bool` |  |

### <a name="val-halonode"></a>`haloNode`

```sml
val haloNode : {haloColor : Color.t, haloWidthPt : real, node : Draw.node} -> Draw.node
```

`haloNode cfg` wraps text `node` with a legible stroked outline halo in `haloColor`.

Supports [`Draw.Paragraph`](../../draw/sig/DRAW.md#con-paragraph), [`DrawTextPath`](../../draw/str/DrawTextPath.md) outputs, [`Draw.GlyphRun`](../../draw/sig/DRAW.md#con-glyphrun), [`Draw.Math`](../../draw/sig/DRAW.md#con-math), and nested [`Draw.Group`](../../draw/sig/DRAW.md#con-group) nodes.

**Example** `let val n = drawText {book = FontBook.default (), theme = VizTheme.publication, sizePt = 10.0, color = Color.black, origin = Geom2d.pt (10.0, 10.0), anchorX = 0.0, anchorY = 0.0, maxWidthPt = NONE, align = FontLayout.AlignLeft, tabularNums = true} "A" in case haloNode {haloColor = Color.white, haloWidthPt = 1.5, node = n} of Draw.Group _ => true | _ => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-halonode.halocolor"></a>`haloColor` | `Color.t` |  |
| <a name="fld-halonode.halowidthpt"></a>`haloWidthPt` | `real` |  |
| <a name="fld-halonode.node"></a>`node` | `Draw.node` |  |

---

<sub>Generated by runedoc from lib/viz/viz\_text\_sig.sml; do not edit.</sub>
