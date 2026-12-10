(* Demand-loaded bidirectional SVG 1.1/2 <-> Draw.scene bridge and pure-SML
   SVG software rasterizer inside lib/svg (lib/svg -> lib/draw -> lib/image).

   Area: Graphics *)
signature SVG_DRAW =
sig
  (* ---- Types ---- *)

  (* Safety caps bounding `<use>` reference nesting depth and total emitted scene nodes. *)
  type import_limits = {maxUseDepth : int, maxNodes : int}

  (* Options controlling SVG export: interactive tag emission, glyph deduplication,
     and opaque background enforcement. *)
  type export_options = {
    includeTags : bool,
    dedupGlyphs : bool,
    requireBackground : bool
  }

  (* ---- Defaults, conversion, and rasterization ---- *)

  (* Default SVG import limits: `maxUseDepth = 32` and `maxNodes = 100000`.

     Example: `#maxUseDepth defaultImportLimits = 32 andalso #maxNodes defaultImportLimits = 100000` *)
  val defaultImportLimits : import_limits

  (* Default export options matching `fromDraw`: `includeTags = true`, `dedupGlyphs = false`, and `requireBackground = false`.

     Example: `#includeTags defaultExportOptions andalso not (#dedupGlyphs defaultExportOptions) andalso not (#requireBackground defaultExportOptions)` *)
  val defaultExportOptions : export_options

  (* Compact static export options for documentation figures: `includeTags = false`, `dedupGlyphs = true`, and `requireBackground = false`.

     Example: `not (#includeTags staticExportOptions) andalso #dedupGlyphs staticExportOptions andalso not (#requireBackground staticExportOptions)` *)
  val staticExportOptions : export_options

  (* `toDraw book doc` converts SVG 1.1/2 document `doc` into a `Draw.scene` using `book`.

     Uses `defaultImportLimits` and applies CSS Level 4 cascading, `<defs>`/`<use>`,
     `<clipPath>`, `<mask>`, gradients, patterns, images, and text shaping.

     Raises: `Svg.SvgError` if `<use>` cycles or expansion exceed `defaultImportLimits`.

     Example: `let val b = FontBook.default () val sc = toDraw b (SvgBuild.doc {width = 100.0, height = 50.0} [SvgBuild.rect [SvgBuild.fillColor Color.black] {x = 0.0, y = 0.0, width = 20.0, height = 10.0}]) in Real.== (#widthPt sc, 100.0) andalso Real.== (#heightPt sc, 50.0) end` *)
  val toDraw : FontBook.t -> Svg.document -> Draw.scene

  (* `toDrawWithLimits (book, lim) doc` converts SVG document `doc` into a `Draw.scene` under `lim`.

     Raises: `Svg.SvgError` with code `"USE-EXPANSION-LIMIT"` when `<use>` nesting, cycles,
     or expanded node counts exceed `lim`.

     Example: `let val b = FontBook.default () val sc = toDrawWithLimits (b, {maxUseDepth = 8, maxNodes = 1000}) (SvgBuild.doc {width = 40.0, height = 30.0} []) in Real.== (#widthPt sc, 40.0) andalso Real.== (#heightPt sc, 30.0) end` *)
  val toDrawWithLimits : FontBook.t * import_limits -> Svg.document -> Draw.scene

  (* `fromDraw sc` exports native 2D scene `sc` into an SVG 2 `Svg.document`.

     Preserves vector contours, solid/gradient/pattern paints, clips, masks, opacity,
     blend modes, tagged IDs, raster images, and text/math outlines.

     Example: `let val sc : Draw.scene = {widthPt = 64.0, heightPt = 32.0, background = SOME Color.white, root = Draw.Fill {contours = DrawPath.rect {minX = 4.0, minY = 4.0, maxX = 20.0, maxY = 12.0}, rule = Draw.NonZero, paint = Draw.Solid Color.black}} val d = fromDraw sc in Option.isSome (#viewBox (#root d)) end` *)
  val fromDraw : Draw.scene -> Svg.document

  (* `fromDrawWith opts sc` converts native 2D scene `sc` into an `Svg.document` under `opts`.

     Strips `Draw.Tagged` wrappers when `#includeTags opts` is `false`, deduplicates
     repeated glyph outlines across `Draw.GlyphRun`, `Draw.Paragraph`, and `Draw.Math`
     via `<defs>`/`<use>` when `#dedupGlyphs opts` is `true` (keeping single-use glyphs
     inline), and enforces `#background sc` when `#requireBackground opts` is `true`.

     Raises: `Svg.SvgError` with code `"SVG-MISSING-BACKGROUND"` when `#requireBackground opts` is `true` and `#background sc` is `NONE`.

     Example: `let val sc : Draw.scene = {widthPt = 64.0, heightPt = 32.0, background = SOME Color.white, root = Draw.Fill {contours = DrawPath.rect {minX = 4.0, minY = 4.0, maxX = 20.0, maxY = 12.0}, rule = Draw.NonZero, paint = Draw.Solid Color.black}} val d = fromDrawWith staticExportOptions sc in Option.isSome (#viewBox (#root d)) end` *)
  val fromDrawWith : export_options -> Draw.scene -> Svg.document

  (* `rasterize (book, opts) doc` converts `doc` via `toDraw` and rasterizes it to `Image.t`.

     Composes `DrawRaster.rasterize (book, opts)` with `toDraw book doc`.

     Raises: `Svg.SvgError` on exceeded import limits, or `DrawRaster.RasterLimitError` on exceeded raster limits.

     Example: `let val b = FontBook.default () val opts : DrawRaster.options = {dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone, lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits} val img = rasterize (b, opts) (SvgBuild.doc {width = 16.0, height = 12.0} [SvgBuild.rect [SvgBuild.fillColor Color.black] {x = 0.0, y = 0.0, width = 16.0, height = 12.0}]) in Image.width img = 16 andalso Image.height img = 12 end` *)
  val rasterize : FontBook.t * DrawRaster.options -> Svg.document -> Image.t
end
