(* FreeType-style auto-hinter, analytical signed-trapezoid glyph rasterizer,
   and bounded LRU glyph cache.

   Supports linear-light `GrayscaleAA`, 5-tap FIR `SubpixelLcdRgb`, and
   exact Euclidean `Sdf` masks.

   Area: Graphics *)
signature FONT_RASTER =
sig
  (* ---- Types ---- *)

  (* Outline grid-fitting mode applied prior to rasterization. *)
  datatype hint_mode =
      HintNone     (* Preserve exact unhinted fractional outlines for subpixel and high-DPI rendering. *)
    | HintAutoGrid (* Snap horizontal alignment blue zones and dominant stems to pixel grid lines. *)

  (* Coverage mask representation emitted by `rasterizeGlyph`. *)
  datatype mask_kind =
      GrayscaleAA               (* 1-byte per pixel analytical grayscale coverage (`0..255`). *)
    | SubpixelLcdRgb            (* 3-byte per pixel RGB subpixel coverage filtered with a 5-tap FIR kernel. *)
    | Sdf of {spreadPx : real}  (* 1-byte per pixel signed Euclidean distance field normalized by `spreadPx`. *)

  (* A rasterized glyph coverage bitmap positioned relative to the glyph origin `(0, 0)`. *)
  type glyph_bitmap = {
    leftPx : int,
    topPx : int,
    width : int,
    height : int,
    stride : int,
    kind : mask_kind,
    data : Word8Vector.vector
  }

  (* Mutable bounded least-recently-used cache of rasterized `glyph_bitmap` entries. *)
  type cache

  (* ---- Cache management, glyph rasterization, and compositing ---- *)

  (* `createCache cfg` allocates an empty bounded LRU glyph cache capped at `maxEntries` and `maxBytes`.

     Example: `let val c = createCache {maxEntries = 16, maxBytes = 65536} val st = cacheStats c in #entries st = 0 andalso #hits st = 0 end` *)
  val createCache : {maxEntries : int, maxBytes : int} -> cache

  (* `cacheStats c` returns the current entry count, cached byte footprint, hit count, and miss count of `c`.

     Example: `let val c = createCache {maxEntries = 8, maxBytes = 16384} in #bytes (cacheStats c) = 0 end` *)
  val cacheStats : cache -> {entries : int, bytes : int, hits : int, misses : int}

  (* `rasterizeGlyph c req` rasterizes glyph `glyphId` of `font` at `sizePx` pixels with subpixel shift, hinting, and mask format, caching the result in `c`.

     Example: `let val b = FontBook.default () val f = FontBook.resolve (b, FontBook.defaultQuery) val g = Option.valOf (OpenType.glyphId (f, 65)) val c = createCache {maxEntries = 16, maxBytes = 65536} val bm = rasterizeGlyph c {font = f, glyphId = g, sizePx = 16.0, subpixelX = 0.0, subpixelY = 0.0, hint = HintNone, kind = GrayscaleAA} in #width bm > 0 andalso #height bm > 0 end` *)
  val rasterizeGlyph : cache -> {
    font : OpenType.font,
    glyphId : int,
    sizePx : real,
    subpixelX : real,
    subpixelY : real,
    hint : hint_mode,
    kind : mask_kind
  } -> glyph_bitmap

  (* `compositeParagraph c cfg para` renders every glyph and math rule of `para` onto a copy of `dst` using linear-light sRGB compositing.

     Example: `let val b = FontBook.default () val p = FontLayout.layoutParagraph {book = b, typeface = FontBook.latinModernPair, sizePt = 12.0, maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr, wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true} "A" val dst = Image.tabulate {width = 32, height = 32, layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated} (fn _ => (1.0, 1.0, 1.0, 1.0)) val c = createCache {maxEntries = 16, maxBytes = 65536} val out = compositeParagraph c {dst = dst, xPx = 2.0, yPx = 2.0, color = Color.black, dpi = 96.0, hint = HintNone, lcd = false} p in Image.width out = 32 end` *)
  val compositeParagraph : cache -> {
    dst : Image.t,
    xPx : real,
    yPx : real,
    color : Color.t,
    dpi : real,
    hint : hint_mode,
    lcd : bool
  } -> FontLayout.paragraph -> Image.t

  (* `compositeMathBox c cfg box` renders every glyph and rule of `box` onto a copy of `dst` with its baseline at `(xPx, yPx)` using linear-light sRGB compositing.

     Example: `let val b = FontBook.default () val m = FontMath.typeset (b, {typeface = FontBook.latinModernPair, sizePt = 12.0, style = FontMath.DisplayStyle}) "x+1" val dst = Image.tabulate {width = 48, height = 32, layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated} (fn _ => (1.0, 1.0, 1.0, 1.0)) val c = createCache {maxEntries = 16, maxBytes = 65536} val out = compositeMathBox c {dst = dst, xPx = 4.0, yPx = 20.0, color = Color.black, dpi = 96.0} m in Image.height out = 32 end` *)
  val compositeMathBox : cache -> {
    dst : Image.t,
    xPx : real,
    yPx : real,
    color : Color.t,
    dpi : real
  } -> FontMath.math_box -> Image.t
end
