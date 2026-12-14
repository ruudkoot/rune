(* Pure-SML 2D analytical area-coverage scanline software rasterizer to
   lib/image with linear-sRGB blending, Oklab/LinearRGB gradients, dirty-rect
   clipping, persistent glyph caching, and bounds.

   Area: Graphics *)
signature DRAW_RASTER =
sig
  (* ---- Types and exceptions ---- *)

  (* Hard safety caps bounding output dimensions, total pixels, and scene recursion depth. *)
  type limits = {
    maxWidthPx : int,
    maxHeightPx : int,
    maxPixels : int,
    maxDepth : int
  }

  (* Integer pixel sub-rectangle for dirty-rect partial rasterization (`clipRectPx`). *)
  type rect_px = {x : int, y : int, width : int, height : int}

  (* Rasterization DPI, curve flattening tolerance, text hinting/LCD settings, scissor rect, and limits. *)
  type options = {
    dpi : real,
    tolerancePx : real,
    hintText : FontRaster.hint_mode,
    lcdText : bool,
    clipRectPx : rect_px option,
    limits : limits
  }

  (* Raised when scene dimensions, DPI, pixel count, `clipRectPx`, or scene nesting depth violate `limits`. *)
  exception RasterLimitError of string

  (* ---- Defaults and rasterization entry points ---- *)

  (* Default safety limits (`16384 x 16384`, `64,000,000` pixels, nesting depth `64`).

     Example: `#maxWidthPx defaultLimits = 16384 andalso #maxDepth defaultLimits = 64` *)
  val defaultLimits : limits

  (* Default options: `96.0` DPI, `0.05` px flatness, `FontRaster.HintNone`, grayscale text, no scissor rect.

     Example: `Real.== (#dpi defaultOptions, 96.0) andalso not (#lcdText defaultOptions)` *)
  val defaultOptions : options

  (* `rasterize (book, opts) sc` renders 2D vector scene `sc` to an `Image.Rgba8` `Image.SRgb` image.

     Composites all geometry, gradients, patterns, clips, masks, and text/math in premultiplied linear sRGB.

     Raises: `RasterLimitError` if dimensions, pixel count, `clipRectPx`, or recursion depth violate `opts`.

     Example: `let val b = FontBook.default () val sc = {widthPt = 16.0, heightPt = 16.0, background = SOME Color.white, root = Draw.Empty} val img = rasterize (b, {dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone, lcdText = false, clipRectPx = NONE, limits = defaultLimits}) sc in Image.width img = 16 andalso Image.height img = 16 end` *)
  val rasterize : FontBook.t * options -> Draw.scene -> Image.t

  (* `rasterizeWithCache (cache, book, opts) sc` renders `sc` while reusing persistent glyph cache `cache`.

     Identical pixel output to `rasterize`, retaining rasterized glyphs in `cache` across animation or hover frames.

     Raises: `RasterLimitError` if dimensions, pixel count, `clipRectPx`, or recursion depth violate `opts`.

     Example: `let val b = FontBook.default () val c = FontRaster.createCache {maxEntries = 32, maxBytes = 65536} val sc = {widthPt = 12.0, heightPt = 8.0, background = SOME Color.black, root = Draw.Empty} val img = rasterizeWithCache (c, b, {dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone, lcdText = false, clipRectPx = NONE, limits = defaultLimits}) sc in Image.width img = 12 andalso Image.height img = 8 end` *)
  val rasterizeWithCache : FontRaster.cache * FontBook.t * options -> Draw.scene -> Image.t
end
