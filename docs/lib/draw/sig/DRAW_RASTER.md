# signature DRAW_RASTER

[2D and 3D vector graphics](../README.md) &rsaquo; Graphics &rsaquo; **DRAW_RASTER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/draw/draw\_raster\_sig.sml](../../../../lib/draw/draw_raster_sig.sml) |

## Synopsis

```sml
signature DRAW_RASTER
structure DrawRaster :> DRAW_RASTER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DrawRaster`](../str/DrawRaster.md) |  | [lib/draw/draw\_raster.sml](../../../../lib/draw/draw_raster.sml) |

Pure-SML 2D analytical area-coverage scanline software rasterizer to
lib/image with linear-sRGB blending, Oklab/LinearRGB gradients, dirty-rect
clipping, persistent glyph caching, and bounds.

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Defaults and rasterization entry points](#defaults-and-rasterization-entry-points)

## Interface

<pre>
signature DRAW_RASTER =
sig
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxwidthpx">maxWidthPx</a> : int,
    <a href="#fld-limits.maxheightpx">maxHeightPx</a> : int,
    <a href="#fld-limits.maxpixels">maxPixels</a> : int,
    <a href="#fld-limits.maxdepth">maxDepth</a> : int
  }
  type <a href="#type-rect_px">rect_px</a> = {<a href="#fld-rect_px.x">x</a> : int, <a href="#fld-rect_px.y">y</a> : int, <a href="#fld-rect_px.width">width</a> : int, <a href="#fld-rect_px.height">height</a> : int}
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.dpi">dpi</a> : real,
    <a href="#fld-options.tolerancepx">tolerancePx</a> : real,
    <a href="#fld-options.hinttext">hintText</a> : FontRaster.hint_mode,
    <a href="#fld-options.lcdtext">lcdText</a> : bool,
    <a href="#fld-options.cliprectpx">clipRectPx</a> : rect_px option,
    <a href="#fld-options.limits">limits</a> : limits
  }
  exception <a href="#exn-rasterlimiterror">RasterLimitError</a> of string
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-rasterize">rasterize</a> : FontBook.t * options -&gt; Draw.scene -&gt; Image.t
  val <a href="#val-rasterizewithcache">rasterizeWithCache</a> : FontRaster.cache * FontBook.t * options -&gt; Draw.scene -&gt; Image.t
end
</pre>

## Types and exceptions

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxWidthPx : int,
  maxHeightPx : int,
  maxPixels : int,
  maxDepth : int
}
```

Hard safety caps bounding output dimensions, total pixels, and scene recursion depth.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxwidthpx"></a>`maxWidthPx` | `int` |  |
| <a name="fld-limits.maxheightpx"></a>`maxHeightPx` | `int` |  |
| <a name="fld-limits.maxpixels"></a>`maxPixels` | `int` |  |
| <a name="fld-limits.maxdepth"></a>`maxDepth` | `int` |  |

### <a name="type-rect_px"></a>`rect_px`

```sml
type rect_px = {x : int, y : int, width : int, height : int}
```

Integer pixel sub-rectangle for dirty-rect partial rasterization (`clipRectPx`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rect_px.x"></a>`x` | `int` |  |
| <a name="fld-rect_px.y"></a>`y` | `int` |  |
| <a name="fld-rect_px.width"></a>`width` | `int` |  |
| <a name="fld-rect_px.height"></a>`height` | `int` |  |

### <a name="type-options"></a>`options`

```sml
type options = {
  dpi : real,
  tolerancePx : real,
  hintText : FontRaster.hint_mode,
  lcdText : bool,
  clipRectPx : rect_px option,
  limits : limits
}
```

Rasterization DPI, curve flattening tolerance, text hinting/LCD settings, scissor rect, and limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.dpi"></a>`dpi` | `real` |  |
| <a name="fld-options.tolerancepx"></a>`tolerancePx` | `real` |  |
| <a name="fld-options.hinttext"></a>`hintText` | `FontRaster.hint_mode` |  |
| <a name="fld-options.lcdtext"></a>`lcdText` | `bool` |  |
| <a name="fld-options.cliprectpx"></a>`clipRectPx` | `rect_px option` |  |
| <a name="fld-options.limits"></a>`limits` | `limits` |  |

### <a name="exn-rasterlimiterror"></a>`RasterLimitError`

```sml
exception RasterLimitError of string
```

Raised when scene dimensions, DPI, pixel count, `clipRectPx`, or scene nesting depth violate [`limits`](#type-limits).

## Defaults and rasterization entry points

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default safety limits (`16384 x 16384`, `64,000,000` pixels, nesting depth `64`).

**Example** `#maxWidthPx defaultLimits = 16384 andalso #maxDepth defaultLimits = 64`

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default options: `96.0` DPI, `0.05` px flatness, [`FontRaster.HintNone`](../../font/sig/FONT_RASTER.md#con-hintnone), grayscale text, no scissor rect.

**Example** `Real.== (#dpi defaultOptions, 96.0) andalso not (#lcdText defaultOptions)`

### <a name="val-rasterize"></a>`rasterize`

```sml
val rasterize : FontBook.t * options -> Draw.scene -> Image.t
```

`rasterize (book, opts) sc` renders 2D vector scene `sc` to an [`Image.Rgba8`](../../image/sig/IMAGE.md#con-rgba8) [`Image.SRgb`](../../image/sig/IMAGE.md#con-srgb) image.

Composites all geometry, gradients, patterns, clips, masks, and text/math in premultiplied linear sRGB.

**Raises** [`RasterLimitError`](#exn-rasterlimiterror) if dimensions, pixel count, `clipRectPx`, or recursion depth violate `opts`.

**Example** `let val b = FontBook.default () val sc = {widthPt = 16.0, heightPt = 16.0, background = SOME Color.white, root = Draw.Empty} val img = rasterize (b, {dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone, lcdText = false, clipRectPx = NONE, limits = defaultLimits}) sc in Image.width img = 16 andalso Image.height img = 16 end`

### <a name="val-rasterizewithcache"></a>`rasterizeWithCache`

```sml
val rasterizeWithCache : FontRaster.cache * FontBook.t * options -> Draw.scene -> Image.t
```

`rasterizeWithCache (cache, book, opts) sc` renders `sc` while reusing persistent glyph cache `cache`.

Identical pixel output to [`rasterize`](#val-rasterize), retaining rasterized glyphs in `cache` across animation or hover frames.

**Raises** [`RasterLimitError`](#exn-rasterlimiterror) if dimensions, pixel count, `clipRectPx`, or recursion depth violate `opts`.

**Example** `let val b = FontBook.default () val c = FontRaster.createCache {maxEntries = 32, maxBytes = 65536} val sc = {widthPt = 12.0, heightPt = 8.0, background = SOME Color.black, root = Draw.Empty} val img = rasterizeWithCache (c, b, {dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone, lcdText = false, clipRectPx = NONE, limits = defaultLimits}) sc in Image.width img = 12 andalso Image.height img = 8 end`

---

<sub>Generated by runedoc from lib/draw/draw\_raster\_sig.sml; do not edit.</sub>
