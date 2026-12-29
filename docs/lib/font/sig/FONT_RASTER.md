# signature FONT_RASTER

[Font shaping, LaTeX math, and rasterization](../README.md) &rsaquo; Graphics &rsaquo; **FONT_RASTER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/font/font\_raster\_sig.sml](../../../../lib/font/font_raster_sig.sml) |

## Synopsis

```sml
signature FONT_RASTER
structure FontRaster :> FONT_RASTER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FontRaster`](../str/FontRaster.md) |  | [lib/font/font\_raster.sml](../../../../lib/font/font_raster.sml) |

FreeType-style auto-hinter, analytical signed-trapezoid glyph rasterizer,
and bounded LRU glyph cache.

Supports linear-light [`GrayscaleAA`](#con-grayscaleaa), 5-tap FIR [`SubpixelLcdRgb`](#con-subpixellcdrgb), and
exact Euclidean [`Sdf`](#con-sdf) masks.

## Contents

[Types](#types) &middot;
[Cache management, glyph rasterization, and compositing](#cache-management-glyph-rasterization-and-compositing)

## Interface

<pre>
signature FONT_RASTER =
sig
  datatype <a href="#type-hint_mode">hint_mode</a> =
      <a href="#con-hintnone">HintNone</a>
    | <a href="#con-hintautogrid">HintAutoGrid</a>
  datatype <a href="#type-mask_kind">mask_kind</a> =
      <a href="#con-grayscaleaa">GrayscaleAA</a>
    | <a href="#con-subpixellcdrgb">SubpixelLcdRgb</a>
    | <a href="#con-sdf">Sdf</a> of {<a href="#fld-sdf.spreadpx">spreadPx</a> : real}
  type <a href="#type-glyph_bitmap">glyph_bitmap</a> = {
    <a href="#fld-glyph_bitmap.leftpx">leftPx</a> : int,
    <a href="#fld-glyph_bitmap.toppx">topPx</a> : int,
    <a href="#fld-glyph_bitmap.width">width</a> : int,
    <a href="#fld-glyph_bitmap.height">height</a> : int,
    <a href="#fld-glyph_bitmap.stride">stride</a> : int,
    <a href="#fld-glyph_bitmap.kind">kind</a> : mask_kind,
    <a href="#fld-glyph_bitmap.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-cache">cache</a>
  val <a href="#val-createcache">createCache</a> : {<a href="#fld-createcache.maxentries">maxEntries</a> : int, <a href="#fld-createcache.maxbytes">maxBytes</a> : int} -&gt; cache
  val <a href="#val-cachestats">cacheStats</a> : cache -&gt; {<a href="#fld-cachestats.entries">entries</a> : int, <a href="#fld-cachestats.bytes">bytes</a> : int, <a href="#fld-cachestats.hits">hits</a> : int, <a href="#fld-cachestats.misses">misses</a> : int}
  val <a href="#val-rasterizeglyph">rasterizeGlyph</a> : cache -&gt; {
    <a href="#fld-rasterizeglyph.font">font</a> : OpenType.font,
    <a href="#fld-rasterizeglyph.glyphid">glyphId</a> : int,
    <a href="#fld-rasterizeglyph.sizepx">sizePx</a> : real,
    <a href="#fld-rasterizeglyph.subpixelx">subpixelX</a> : real,
    <a href="#fld-rasterizeglyph.subpixely">subpixelY</a> : real,
    <a href="#fld-rasterizeglyph.hint">hint</a> : hint_mode,
    <a href="#fld-rasterizeglyph.kind">kind</a> : mask_kind
  } -&gt; glyph_bitmap
  val <a href="#val-compositeparagraph">compositeParagraph</a> : cache -&gt; {
    <a href="#fld-compositeparagraph.dst">dst</a> : Image.t,
    <a href="#fld-compositeparagraph.xpx">xPx</a> : real,
    <a href="#fld-compositeparagraph.ypx">yPx</a> : real,
    <a href="#fld-compositeparagraph.color">color</a> : Color.t,
    <a href="#fld-compositeparagraph.dpi">dpi</a> : real,
    <a href="#fld-compositeparagraph.hint">hint</a> : hint_mode,
    <a href="#fld-compositeparagraph.lcd">lcd</a> : bool
  } -&gt; FontLayout.paragraph -&gt; Image.t
  val <a href="#val-compositemathbox">compositeMathBox</a> : cache -&gt; {
    <a href="#fld-compositemathbox.dst">dst</a> : Image.t,
    <a href="#fld-compositemathbox.xpx">xPx</a> : real,
    <a href="#fld-compositemathbox.ypx">yPx</a> : real,
    <a href="#fld-compositemathbox.color">color</a> : Color.t,
    <a href="#fld-compositemathbox.dpi">dpi</a> : real
  } -&gt; FontMath.math_box -&gt; Image.t
end
</pre>

## Types

### <a name="type-hint_mode"></a>`hint_mode`

```sml
datatype hint_mode =
    HintNone
  | HintAutoGrid
```

Outline grid-fitting mode applied prior to rasterization.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hintnone"></a>`HintNone` |  | Preserve exact unhinted fractional outlines for subpixel and high-DPI rendering. |
| <a name="con-hintautogrid"></a>`HintAutoGrid` |  | Snap horizontal alignment blue zones and dominant stems to pixel grid lines. |

### <a name="type-mask_kind"></a>`mask_kind`

```sml
datatype mask_kind =
    GrayscaleAA
  | SubpixelLcdRgb
  | Sdf of {spreadPx : real}
```

Coverage mask representation emitted by [`rasterizeGlyph`](#val-rasterizeglyph).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-grayscaleaa"></a>`GrayscaleAA` |  | 1-byte per pixel analytical grayscale coverage (`0..255`). |
| <a name="con-subpixellcdrgb"></a>`SubpixelLcdRgb` |  | 3-byte per pixel RGB subpixel coverage filtered with a 5-tap FIR kernel. |
| <a name="con-sdf"></a>`Sdf` | `{spreadPx : real}` | 1-byte per pixel signed Euclidean distance field normalized by `spreadPx`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdf.spreadpx"></a>`spreadPx` | `real` |  |

### <a name="type-glyph_bitmap"></a>`glyph_bitmap`

```sml
type glyph_bitmap = {
  leftPx : int,
  topPx : int,
  width : int,
  height : int,
  stride : int,
  kind : mask_kind,
  data : Word8Vector.vector
}
```

A rasterized glyph coverage bitmap positioned relative to the glyph origin `(0, 0)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-glyph_bitmap.leftpx"></a>`leftPx` | `int` |  |
| <a name="fld-glyph_bitmap.toppx"></a>`topPx` | `int` |  |
| <a name="fld-glyph_bitmap.width"></a>`width` | `int` |  |
| <a name="fld-glyph_bitmap.height"></a>`height` | `int` |  |
| <a name="fld-glyph_bitmap.stride"></a>`stride` | `int` |  |
| <a name="fld-glyph_bitmap.kind"></a>`kind` | `mask_kind` |  |
| <a name="fld-glyph_bitmap.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-cache"></a>`cache`

```sml
type cache
```

Mutable bounded least-recently-used cache of rasterized [`glyph_bitmap`](#type-glyph_bitmap) entries.

## Cache management, glyph rasterization, and compositing

### <a name="val-createcache"></a>`createCache`

```sml
val createCache : {maxEntries : int, maxBytes : int} -> cache
```

`createCache cfg` allocates an empty bounded LRU glyph cache capped at `maxEntries` and `maxBytes`.

**Example** `let val c = createCache {maxEntries = 16, maxBytes = 65536} val st = cacheStats c in #entries st = 0 andalso #hits st = 0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createcache.maxentries"></a>`maxEntries` | `int` |  |
| <a name="fld-createcache.maxbytes"></a>`maxBytes` | `int` |  |

### <a name="val-cachestats"></a>`cacheStats`

```sml
val cacheStats : cache -> {entries : int, bytes : int, hits : int, misses : int}
```

`cacheStats c` returns the current entry count, cached byte footprint, hit count, and miss count of `c`.

**Example** `let val c = createCache {maxEntries = 8, maxBytes = 16384} in #bytes (cacheStats c) = 0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cachestats.entries"></a>`entries` | `int` |  |
| <a name="fld-cachestats.bytes"></a>`bytes` | `int` |  |
| <a name="fld-cachestats.hits"></a>`hits` | `int` |  |
| <a name="fld-cachestats.misses"></a>`misses` | `int` |  |

### <a name="val-rasterizeglyph"></a>`rasterizeGlyph`

```sml
val rasterizeGlyph : cache -> {
  font : OpenType.font,
  glyphId : int,
  sizePx : real,
  subpixelX : real,
  subpixelY : real,
  hint : hint_mode,
  kind : mask_kind
} -> glyph_bitmap
```

`rasterizeGlyph c req` rasterizes glyph `glyphId` of `font` at `sizePx` pixels with subpixel shift, hinting, and mask format, caching the result in `c`.

**Example** `let val b = FontBook.default () val f = FontBook.resolve (b, FontBook.defaultQuery) val g = Option.valOf (OpenType.glyphId (f, 65)) val c = createCache {maxEntries = 16, maxBytes = 65536} val bm = rasterizeGlyph c {font = f, glyphId = g, sizePx = 16.0, subpixelX = 0.0, subpixelY = 0.0, hint = HintNone, kind = GrayscaleAA} in #width bm > 0 andalso #height bm > 0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rasterizeglyph.font"></a>`font` | `OpenType.font` |  |
| <a name="fld-rasterizeglyph.glyphid"></a>`glyphId` | `int` |  |
| <a name="fld-rasterizeglyph.sizepx"></a>`sizePx` | `real` |  |
| <a name="fld-rasterizeglyph.subpixelx"></a>`subpixelX` | `real` |  |
| <a name="fld-rasterizeglyph.subpixely"></a>`subpixelY` | `real` |  |
| <a name="fld-rasterizeglyph.hint"></a>`hint` | `hint_mode` |  |
| <a name="fld-rasterizeglyph.kind"></a>`kind` | `mask_kind` |  |

### <a name="val-compositeparagraph"></a>`compositeParagraph`

```sml
val compositeParagraph : cache -> {
  dst : Image.t,
  xPx : real,
  yPx : real,
  color : Color.t,
  dpi : real,
  hint : hint_mode,
  lcd : bool
} -> FontLayout.paragraph -> Image.t
```

`compositeParagraph c cfg para` renders every glyph and math rule of `para` onto a copy of `dst` using linear-light sRGB compositing.

**Example** `let val b = FontBook.default () val p = FontLayout.layoutParagraph {book = b, typeface = FontBook.latinModernPair, sizePt = 12.0, maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr, wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true} "A" val dst = Image.tabulate {width = 32, height = 32, layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated} (fn _ => (1.0, 1.0, 1.0, 1.0)) val c = createCache {maxEntries = 16, maxBytes = 65536} val out = compositeParagraph c {dst = dst, xPx = 2.0, yPx = 2.0, color = Color.black, dpi = 96.0, hint = HintNone, lcd = false} p in Image.width out = 32 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compositeparagraph.dst"></a>`dst` | `Image.t` |  |
| <a name="fld-compositeparagraph.xpx"></a>`xPx` | `real` |  |
| <a name="fld-compositeparagraph.ypx"></a>`yPx` | `real` |  |
| <a name="fld-compositeparagraph.color"></a>`color` | `Color.t` |  |
| <a name="fld-compositeparagraph.dpi"></a>`dpi` | `real` |  |
| <a name="fld-compositeparagraph.hint"></a>`hint` | `hint_mode` |  |
| <a name="fld-compositeparagraph.lcd"></a>`lcd` | `bool` |  |

### <a name="val-compositemathbox"></a>`compositeMathBox`

```sml
val compositeMathBox : cache -> {
  dst : Image.t,
  xPx : real,
  yPx : real,
  color : Color.t,
  dpi : real
} -> FontMath.math_box -> Image.t
```

`compositeMathBox c cfg box` renders every glyph and rule of `box` onto a copy of `dst` with its baseline at `(xPx, yPx)` using linear-light sRGB compositing.

**Example** `let val b = FontBook.default () val m = FontMath.typeset (b, {typeface = FontBook.latinModernPair, sizePt = 12.0, style = FontMath.DisplayStyle}) "x+1" val dst = Image.tabulate {width = 48, height = 32, layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated} (fn _ => (1.0, 1.0, 1.0, 1.0)) val c = createCache {maxEntries = 16, maxBytes = 65536} val out = compositeMathBox c {dst = dst, xPx = 4.0, yPx = 20.0, color = Color.black, dpi = 96.0} m in Image.height out = 32 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compositemathbox.dst"></a>`dst` | `Image.t` |  |
| <a name="fld-compositemathbox.xpx"></a>`xPx` | `real` |  |
| <a name="fld-compositemathbox.ypx"></a>`yPx` | `real` |  |
| <a name="fld-compositemathbox.color"></a>`color` | `Color.t` |  |
| <a name="fld-compositemathbox.dpi"></a>`dpi` | `real` |  |

---

<sub>Generated by runedoc from lib/font/font\_raster\_sig.sml; do not edit.</sub>
