# signature SVG_DRAW

[SVG Drawing and Rasterization](../README.md) &rsaquo; Graphics &rsaquo; **SVG_DRAW**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/svg/draw/svg\_draw\_sig.sml](../../../../lib/svg/draw/svg_draw_sig.sml) |

## Synopsis

```sml
signature SVG_DRAW
structure SvgDraw :> SVG_DRAW
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SvgDraw`](../str/SvgDraw.md) |  | [lib/svg/draw/svg\_draw.sml](../../../../lib/svg/draw/svg_draw.sml) |

Demand-loaded bidirectional SVG 1.1/2 \<-\> Draw.scene bridge and pure-SML
SVG software rasterizer inside lib/svg (lib/svg -\> lib/draw -\> lib/image).

## Contents

[Types](#types) &middot;
[Defaults, conversion, and rasterization](#defaults-conversion-and-rasterization)

## Interface

<pre>
signature SVG_DRAW =
sig
  type <a href="#type-import_limits">import_limits</a> = {<a href="#fld-import_limits.maxusedepth">maxUseDepth</a> : int, <a href="#fld-import_limits.maxnodes">maxNodes</a> : int}
  type <a href="#type-export_options">export_options</a> = {
    <a href="#fld-export_options.includetags">includeTags</a> : bool,
    <a href="#fld-export_options.dedupglyphs">dedupGlyphs</a> : bool,
    <a href="#fld-export_options.requirebackground">requireBackground</a> : bool
  }
  val <a href="#val-defaultimportlimits">defaultImportLimits</a> : import_limits
  val <a href="#val-defaultexportoptions">defaultExportOptions</a> : export_options
  val <a href="#val-staticexportoptions">staticExportOptions</a> : export_options
  val <a href="#val-todraw">toDraw</a> : FontBook.t -&gt; Svg.document -&gt; Draw.scene
  val <a href="#val-todrawwithlimits">toDrawWithLimits</a> : FontBook.t * import_limits -&gt; Svg.document -&gt; Draw.scene
  val <a href="#val-fromdraw">fromDraw</a> : Draw.scene -&gt; Svg.document
  val <a href="#val-fromdrawwith">fromDrawWith</a> : export_options -&gt; Draw.scene -&gt; Svg.document
  val <a href="#val-rasterize">rasterize</a> : FontBook.t * DrawRaster.options -&gt; Svg.document -&gt; Image.t
end
</pre>

## Types

### <a name="type-import_limits"></a>`import_limits`

```sml
type import_limits = {maxUseDepth : int, maxNodes : int}
```

Safety caps bounding `<use>` reference nesting depth and total emitted scene nodes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-import_limits.maxusedepth"></a>`maxUseDepth` | `int` |  |
| <a name="fld-import_limits.maxnodes"></a>`maxNodes` | `int` |  |

### <a name="type-export_options"></a>`export_options`

```sml
type export_options = {
  includeTags : bool,
  dedupGlyphs : bool,
  requireBackground : bool
}
```

Options controlling SVG export: interactive tag emission, glyph deduplication,
and opaque background enforcement.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-export_options.includetags"></a>`includeTags` | `bool` |  |
| <a name="fld-export_options.dedupglyphs"></a>`dedupGlyphs` | `bool` |  |
| <a name="fld-export_options.requirebackground"></a>`requireBackground` | `bool` |  |

## Defaults, conversion, and rasterization

### <a name="val-defaultimportlimits"></a>`defaultImportLimits`

```sml
val defaultImportLimits : import_limits
```

Default SVG import limits: `maxUseDepth = 32` and `maxNodes = 100000`.

**Example** `#maxUseDepth defaultImportLimits = 32 andalso #maxNodes defaultImportLimits = 100000`

### <a name="val-defaultexportoptions"></a>`defaultExportOptions`

```sml
val defaultExportOptions : export_options
```

Default export options matching [`fromDraw`](#val-fromdraw): `includeTags = true`, `dedupGlyphs = false`, and `requireBackground = false`.

**Example** `#includeTags defaultExportOptions andalso not (#dedupGlyphs defaultExportOptions) andalso not (#requireBackground defaultExportOptions)`

### <a name="val-staticexportoptions"></a>`staticExportOptions`

```sml
val staticExportOptions : export_options
```

Compact static export options for documentation figures: `includeTags = false`, `dedupGlyphs = true`, and `requireBackground = false`.

**Example** `not (#includeTags staticExportOptions) andalso #dedupGlyphs staticExportOptions andalso not (#requireBackground staticExportOptions)`

### <a name="val-todraw"></a>`toDraw`

```sml
val toDraw : FontBook.t -> Svg.document -> Draw.scene
```

`toDraw book doc` converts SVG 1.1/2 document `doc` into a [`Draw.scene`](../../draw/sig/DRAW.md#type-scene) using `book`.

Uses [`defaultImportLimits`](#val-defaultimportlimits) and applies CSS Level 4 cascading, `<defs>`/`<use>`,
`<clipPath>`, `<mask>`, gradients, patterns, images, and text shaping.

**Raises** [`Svg.SvgError`](../../svg/sig/SVG.md#exn-svgerror) if `<use>` cycles or expansion exceed [`defaultImportLimits`](#val-defaultimportlimits).

**Example** `let val b = FontBook.default () val sc = toDraw b (SvgBuild.doc {width = 100.0, height = 50.0} [SvgBuild.rect [SvgBuild.fillColor Color.black] {x = 0.0, y = 0.0, width = 20.0, height = 10.0}]) in Real.== (#widthPt sc, 100.0) andalso Real.== (#heightPt sc, 50.0) end`

### <a name="val-todrawwithlimits"></a>`toDrawWithLimits`

```sml
val toDrawWithLimits : FontBook.t * import_limits -> Svg.document -> Draw.scene
```

`toDrawWithLimits (book, lim) doc` converts SVG document `doc` into a [`Draw.scene`](../../draw/sig/DRAW.md#type-scene) under `lim`.

**Raises** [`Svg.SvgError`](../../svg/sig/SVG.md#exn-svgerror) with code `"USE-EXPANSION-LIMIT"` when `<use>` nesting, cycles,
or expanded node counts exceed `lim`.

**Example** `let val b = FontBook.default () val sc = toDrawWithLimits (b, {maxUseDepth = 8, maxNodes = 1000}) (SvgBuild.doc {width = 40.0, height = 30.0} []) in Real.== (#widthPt sc, 40.0) andalso Real.== (#heightPt sc, 30.0) end`

### <a name="val-fromdraw"></a>`fromDraw`

```sml
val fromDraw : Draw.scene -> Svg.document
```

`fromDraw sc` exports native 2D scene `sc` into an SVG 2 [`Svg.document`](../../svg/sig/SVG.md#type-document).

Preserves vector contours, solid/gradient/pattern paints, clips, masks, opacity,
blend modes, tagged IDs, raster images, and text/math outlines.

**Example** `let val sc : Draw.scene = {widthPt = 64.0, heightPt = 32.0, background = SOME Color.white, root = Draw.Fill {contours = DrawPath.rect {minX = 4.0, minY = 4.0, maxX = 20.0, maxY = 12.0}, rule = Draw.NonZero, paint = Draw.Solid Color.black}} val d = fromDraw sc in Option.isSome (#viewBox (#root d)) end`

### <a name="val-fromdrawwith"></a>`fromDrawWith`

```sml
val fromDrawWith : export_options -> Draw.scene -> Svg.document
```

`fromDrawWith opts sc` converts native 2D scene `sc` into an [`Svg.document`](../../svg/sig/SVG.md#type-document) under `opts`.

Strips [`Draw.Tagged`](../../draw/sig/DRAW.md#con-tagged) wrappers when `#includeTags opts` is `false`, deduplicates
repeated glyph outlines across [`Draw.GlyphRun`](../../draw/sig/DRAW.md#con-glyphrun), [`Draw.Paragraph`](../../draw/sig/DRAW.md#con-paragraph), and [`Draw.Math`](../../draw/sig/DRAW.md#con-math)
via `<defs>`/`<use>` when `#dedupGlyphs opts` is `true` (keeping single-use glyphs
inline), and enforces `#background sc` when `#requireBackground opts` is `true`.

**Raises** [`Svg.SvgError`](../../svg/sig/SVG.md#exn-svgerror) with code `"SVG-MISSING-BACKGROUND"` when `#requireBackground opts` is `true` and `#background sc` is `NONE`.

**Example** `let val sc : Draw.scene = {widthPt = 64.0, heightPt = 32.0, background = SOME Color.white, root = Draw.Fill {contours = DrawPath.rect {minX = 4.0, minY = 4.0, maxX = 20.0, maxY = 12.0}, rule = Draw.NonZero, paint = Draw.Solid Color.black}} val d = fromDrawWith staticExportOptions sc in Option.isSome (#viewBox (#root d)) end`

### <a name="val-rasterize"></a>`rasterize`

```sml
val rasterize : FontBook.t * DrawRaster.options -> Svg.document -> Image.t
```

`rasterize (book, opts) doc` converts `doc` via [`toDraw`](#val-todraw) and rasterizes it to [`Image.t`](../../image/sig/IMAGE.md#type-t).

Composes `DrawRaster.rasterize opts` with `toDraw book doc`.

**Raises** [`Svg.SvgError`](../../svg/sig/SVG.md#exn-svgerror) on exceeded import limits, or [`DrawRaster.RasterLimitError`](../../draw/sig/DRAW_RASTER.md#exn-rasterlimiterror) on exceeded raster limits.

**Example** `let val b = FontBook.default () val opts : DrawRaster.options = {dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone, lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits} val img = rasterize (b, opts) (SvgBuild.doc {width = 16.0, height = 12.0} [SvgBuild.rect [SvgBuild.fillColor Color.black] {x = 0.0, y = 0.0, width = 16.0, height = 12.0}]) in Image.width img = 16 andalso Image.height img = 12 end`

---

<sub>Generated by runedoc from lib/svg/draw/svg\_draw\_sig.sml; do not edit.</sub>
