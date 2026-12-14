# signature FONT_SHAPE

[Font shaping, LaTeX math, and rasterization](../README.md) &rsaquo; Graphics &rsaquo; **FONT_SHAPE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/font/font\_shape\_sig.sml](../../../../lib/font/font_shape_sig.sml) |

## Synopsis

```sml
signature FONT_SHAPE
structure FontShape :> FONT_SHAPE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FontShape`](../str/FontShape.md) |  | [lib/font/font\_shape.sml](../../../../lib/font/font_shape.sml) |

HarfBuzz-model OpenType GDEF, GSUB (Lookups 1..8), and GPOS (Lookups 1..9)
shaping engine with kern fallback, Arabic joining, and tabular numerals.

## Contents

[Types](#types) &middot;
[Shaping, measurement, and outline extraction](#shaping-measurement-and-outline-extraction)

## Interface

<pre>
signature FONT_SHAPE =
sig
  type <a href="#type-feature">feature</a> = {<a href="#fld-feature.tag">tag</a> : string, <a href="#fld-feature.value">value</a> : int}
  type <a href="#type-shaped_glyph">shaped_glyph</a> = {
    <a href="#fld-shaped_glyph.font">font</a> : OpenType.font,
    <a href="#fld-shaped_glyph.glyphid">glyphId</a> : int,
    <a href="#fld-shaped_glyph.codepoint">codepoint</a> : int option,
    <a href="#fld-shaped_glyph.cluster">cluster</a> : int,
    <a href="#fld-shaped_glyph.sizept">sizePt</a> : real,
    <a href="#fld-shaped_glyph.xadvancept">xAdvancePt</a> : real,
    <a href="#fld-shaped_glyph.yadvancept">yAdvancePt</a> : real,
    <a href="#fld-shaped_glyph.xoffsetpt">xOffsetPt</a> : real,
    <a href="#fld-shaped_glyph.yoffsetpt">yOffsetPt</a> : real
  }
  type <a href="#type-shape_options">shape_options</a> = {
    <a href="#fld-shape_options.sizept">sizePt</a> : real,
    <a href="#fld-shape_options.script">script</a> : string option,
    <a href="#fld-shape_options.language">language</a> : string option,
    <a href="#fld-shape_options.dir">dir</a> : FontBidi.dir,
    <a href="#fld-shape_options.features">features</a> : feature list,
    <a href="#fld-shape_options.tabularnums">tabularNums</a> : bool
  }
  type <a href="#type-run_metrics">run_metrics</a> = {
    <a href="#fld-run_metrics.advancept">advancePt</a> : real,
    <a href="#fld-run_metrics.ascentpt">ascentPt</a> : real,
    <a href="#fld-run_metrics.descentpt">descentPt</a> : real,
    <a href="#fld-run_metrics.bboxpt">bboxPt</a> : Geom2d.bbox
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : real -&gt; shape_options
  val <a href="#val-shaperun">shapeRun</a> : FontBook.t * FontBook.query * shape_options * string -&gt; shaped_glyph list
  val <a href="#val-measurerun">measureRun</a> : shaped_glyph list -&gt; run_metrics
  val <a href="#val-glyphoutlinept">glyphOutlinePt</a> : shaped_glyph -&gt; Geom2d.segment list list
end
</pre>

## Types

### <a name="type-feature"></a>`feature`

```sml
type feature = {tag : string, value : int}
```

An OpenType feature tag (4 ASCII characters) and integer parameter value (`0` disables, `>= 1` enables).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feature.tag"></a>`tag` | `string` |  |
| <a name="fld-feature.value"></a>`value` | `int` |  |

### <a name="type-shaped_glyph"></a>`shaped_glyph`

```sml
type shaped_glyph = {
  font : OpenType.font,
  glyphId : int,
  codepoint : int option,
  cluster : int,
  sizePt : real,
  xAdvancePt : real,
  yAdvancePt : real,
  xOffsetPt : real,
  yOffsetPt : real
}
```

A single shaped and positioned glyph in visual order with advances and offsets in typographic points.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shaped_glyph.font"></a>`font` | `OpenType.font` |  |
| <a name="fld-shaped_glyph.glyphid"></a>`glyphId` | `int` |  |
| <a name="fld-shaped_glyph.codepoint"></a>`codepoint` | `int option` |  |
| <a name="fld-shaped_glyph.cluster"></a>`cluster` | `int` |  |
| <a name="fld-shaped_glyph.sizept"></a>`sizePt` | `real` |  |
| <a name="fld-shaped_glyph.xadvancept"></a>`xAdvancePt` | `real` |  |
| <a name="fld-shaped_glyph.yadvancept"></a>`yAdvancePt` | `real` |  |
| <a name="fld-shaped_glyph.xoffsetpt"></a>`xOffsetPt` | `real` |  |
| <a name="fld-shaped_glyph.yoffsetpt"></a>`yOffsetPt` | `real` |  |

### <a name="type-shape_options"></a>`shape_options`

```sml
type shape_options = {
  sizePt : real,
  script : string option,
  language : string option,
  dir : FontBidi.dir,
  features : feature list,
  tabularNums : bool
}
```

Configuration controlling script, language, direction, OpenType features, and tabular numerals.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shape_options.sizept"></a>`sizePt` | `real` |  |
| <a name="fld-shape_options.script"></a>`script` | `string option` |  |
| <a name="fld-shape_options.language"></a>`language` | `string option` |  |
| <a name="fld-shape_options.dir"></a>`dir` | `FontBidi.dir` |  |
| <a name="fld-shape_options.features"></a>`features` | `feature list` |  |
| <a name="fld-shape_options.tabularnums"></a>`tabularNums` | `bool` |  |

### <a name="type-run_metrics"></a>`run_metrics`

```sml
type run_metrics = {
  advancePt : real,
  ascentPt : real,
  descentPt : real,
  bboxPt : Geom2d.bbox
}
```

Aggregate advance, vertical line metrics, and tight outline bounding box of a shaped run in points.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-run_metrics.advancept"></a>`advancePt` | `real` |  |
| <a name="fld-run_metrics.ascentpt"></a>`ascentPt` | `real` |  |
| <a name="fld-run_metrics.descentpt"></a>`descentPt` | `real` |  |
| <a name="fld-run_metrics.bboxpt"></a>`bboxPt` | `Geom2d.bbox` |  |

## Shaping, measurement, and outline extraction

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : real -> shape_options
```

`defaultOptions sizePt` returns default LTR shaping options at `sizePt` points with tabular numerals enabled.

**Example** `Real.== (#sizePt (defaultOptions 12.0), 12.0) andalso #tabularNums (defaultOptions 12.0)`

### <a name="val-shaperun"></a>`shapeRun`

```sml
val shapeRun : FontBook.t * FontBook.query * shape_options * string -> shaped_glyph list
```

`shapeRun (book, query, opts, text)` shapes UTF-8 `text` into positioned glyphs using OpenType `GDEF`, `GSUB`, `GPOS`, and `kern`.

Applies per-codepoint font fallback, BiDi mirroring for RTL runs, Arabic contextual joining,
monotonic byte clusters, lookup recursion cap `<= 64`, and expansion cap `<= 8x`.

**Example** `let val b = FontBook.default () val gs = shapeRun (b, FontBook.defaultQuery, defaultOptions 12.0, "Hello") in List.length gs = 5 end`

### <a name="val-measurerun"></a>`measureRun`

```sml
val measureRun : shaped_glyph list -> run_metrics
```

`measureRun glyphs` computes total horizontal advance, maximum ascent, maximum descent, and tight outline bounding box in points.

**Example** `let val b = FontBook.default () val m = measureRun (shapeRun (b, FontBook.defaultQuery, defaultOptions 12.0, "Hi")) in #advancePt m > 0.0 andalso #ascentPt m > 0.0 end`

### <a name="val-glyphoutlinept"></a>`glyphOutlinePt`

```sml
val glyphOutlinePt : shaped_glyph -> Geom2d.segment list list
```

`glyphOutlinePt g` extracts the vector outline contours of shaped glyph `g` scaled to points at `#sizePt g`.

**Example** `let val b = FontBook.default () val gs = shapeRun (b, FontBook.defaultQuery, defaultOptions 12.0, "A") in not (List.null (glyphOutlinePt (List.hd gs))) end`

---

<sub>Generated by runedoc from lib/font/font\_shape\_sig.sml; do not edit.</sub>
